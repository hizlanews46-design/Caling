import "./mock-env.js";
import http from "node:http";
import type { AddressInfo } from "node:net";
import { Server } from "socket.io";
import WebSocket from "ws";
import { createApp } from "../app.js";
import { prisma } from "../lib/prisma.js";
import { redis } from "../lib/redis.js";
import { tokenService } from "../modules/auth/token.service.js";
import { attachSignaling } from "../modules/signaling/signaling.gateway.js";
import { isSafeWebhookUrl } from "../services/b2b/webhook.dispatcher.js";
import { otpService } from "../modules/auth/otp.service.js";
import { backupService } from "../modules/auth/backup.service.js";

async function issueUserAndToken(label: string) {
  const phone = `+88018${String(Math.floor(10000000 + Math.random() * 89999999))}`;
  const user = await prisma.user.create({
    data: {
      phoneNumber: phone,
      publicKey: `pub-${label}-1234567890abcdef`,
      displayName: label,
    },
  });
  const session = await prisma.session.create({
    data: {
      userId: user.id,
      refreshToken: `rt-${label}-${Date.now()}-${Math.random()}`,
      deviceId: `dev-${label}`,
      ip: "127.0.0.1",
      expiresAt: new Date(Date.now() + 3600_000),
    },
  });
  const token = tokenService.signAccess({
    sub: user.id,
    phone,
    deviceId: `dev-${label}`,
    sid: session.id,
  });
  return { user, token, phone };
}

function openWs(port: number, token?: string): Promise<WebSocket> {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${port}/socket.io/?EIO=4&transport=websocket`);
    const timer = setTimeout(() => {
      ws.close();
      reject(new Error("ws timeout"));
    }, 4000);
    ws.on("error", (err) => {
      clearTimeout(timer);
      reject(err);
    });
    ws.on("message", (buf) => {
      const msg = buf.toString("utf8");
      if (msg.startsWith("0")) {
        ws.send(`40${JSON.stringify(token ? { token } : {})}`);
      } else if (msg.startsWith("40") || msg.startsWith("44")) {
        clearTimeout(timer);
        if (msg.startsWith("44")) reject(new Error(msg));
        else resolve(ws);
      }
    });
  });
}

function emitWithAck(ws: WebSocket, event: string, payload: unknown, ackId: number): Promise<unknown> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`ack timeout for ${event}`)), 4000);
    const onMsg = (buf: WebSocket.RawData) => {
      const raw = buf.toString("utf8");
      if (raw.startsWith(`43${ackId}`)) {
        clearTimeout(timer);
        ws.off("message", onMsg);
        const json = JSON.parse(raw.slice(`43${ackId}`.length)) as unknown[];
        resolve(json[0]);
      }
    };
    ws.on("message", onMsg);
    ws.send(`42${ackId}${JSON.stringify([event, payload])}`);
  });
}

async function closeWs(ws: WebSocket) {
  if (ws.readyState === WebSocket.CLOSED) return;
  await new Promise<void>((r) => {
    ws.once("close", () => r());
    ws.close();
  });
}

describe("Security abuse tests", () => {
  let server: http.Server;
  let io: Server;
  let baseUrl: string;
  let port: number;

  beforeAll(async () => {
    const app = await createApp();
    server = http.createServer(app);
    io = new Server(server, {
      cors: { origin: ["http://localhost:3000"], credentials: true },
      maxHttpBufferSize: 1_048_576,
      perMessageDeflate: false,
      allowEIO3: false,
    });
    attachSignaling(io);
    await new Promise<void>((r) => server.listen(0, "127.0.0.1", () => r()));
    port = (server.address() as AddressInfo).port;
    baseUrl = `http://127.0.0.1:${port}`;
  });

  afterAll(async () => {
    await new Promise<void>((r) => io.close(() => r()));
    await new Promise<void>((r) => server.close(() => r()));
    await redis.quit().catch(() => undefined);
  });

  it("blocks unauthenticated access to protected REST endpoints", async () => {
    for (const p of ["/api/calls/history", "/api/calls/ice-servers", "/api/calls/sim-fallback", "/api/users/me", "/api/messages"]) {
      const res = await fetch(`${baseUrl}${p}`);
      expect(res.status).toBe(401);
    }
    const postRes = await fetch(`${baseUrl}/api/calls/sim-fallback`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ destination: "+15551234567", reason: "test" }),
    });
    expect(postRes.status).toBe(401);
  });

  it("rejects unauthenticated and forged-token Socket.io handshakes", async () => {
    await expect(openWs(port)).rejects.toThrow(/UNAUTHORIZED/);
    await expect(openWs(port, "forged.jwt.token")).rejects.toThrow(/UNAUTHORIZED/);
  });

  it("blocks cross-user IDOR on REST call history and sim-fallback logs", async () => {
    const alice = await issueUserAndToken("alice-idor");
    const bob = await issueUserAndToken("bob-idor");

    const createLog = await fetch(`${baseUrl}/api/calls/sim-fallback`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${alice.token}` },
      body: JSON.stringify({ destination: "+8801700000099", reason: "network_drop", transportFrom: "VOIP" }),
    });
    expect(createLog.status).toBe(201);

    const bobLogs = await fetch(`${baseUrl}/api/calls/sim-fallback`, {
      headers: { Authorization: `Bearer ${bob.token}` },
    });
    const bobJson = (await bobLogs.json()) as { data: Array<{ userId: string }> };
    expect(bobLogs.status).toBe(200);
    expect(bobJson.data.every((r) => r.userId === bob.user.id)).toBe(true);
    expect(bobJson.data.length).toBe(0);
  });

  it("blocks IDOR, replay, and oversized payloads on Socket.io signaling", async () => {
    const alice = await issueUserAndToken("alice-sig");
    const bob = await issueUserAndToken("bob-sig");
    const mallory = await issueUserAndToken("mallory-sig");

    const wsA = await openWs(port, alice.token);
    const wsB = await openWs(port, bob.token);
    const wsM = await openWs(port, mallory.token);

    try {
      // Oversized SDP rejected
      const huge = await emitWithAck(wsA, "call:offer", { to: bob.user.id, sdp: "x".repeat(200_000), type: "AUDIO" }, 1);
      expect(huge).toMatchObject({ ok: false, error: "INVALID_PAYLOAD" });

      // Valid offer from Alice to Bob
      const offer = (await emitWithAck(wsA, "call:offer", { to: bob.user.id, sdp: "v=0\r\n", type: "AUDIO" }, 2)) as {
        ok: boolean;
        callId: string;
      };
      expect(offer.ok).toBe(true);

      // Mallory cannot answer or hang up or send ICE for Alice/Bob's call
      const hijackedAnswer = await emitWithAck(wsM, "call:answer", { callId: offer.callId, to: alice.user.id, sdp: "v=0" }, 3);
      expect(hijackedAnswer).toMatchObject({ ok: false, error: "FORBIDDEN" });
      const hijackedIce = await emitWithAck(wsM, "call:ice", { callId: offer.callId, to: alice.user.id, candidate: { candidate: "c" } }, 4);
      expect(hijackedIce).toMatchObject({ ok: false, error: "FORBIDDEN" });
      const hijackedHangup = await emitWithAck(wsM, "call:hangup", { callId: offer.callId, to: alice.user.id }, 5);
      expect(hijackedHangup).toMatchObject({ ok: false, error: "FORBIDDEN" });

      // Bob answers once -> ok; replay -> rejected INVALID_STATE
      const ans1 = await emitWithAck(wsB, "call:answer", { callId: offer.callId, to: alice.user.id, sdp: "v=0" }, 6);
      expect(ans1).toMatchObject({ ok: true });
      const ansReplay = await emitWithAck(wsB, "call:answer", { callId: offer.callId, to: alice.user.id, sdp: "v=0" }, 7);
      expect(ansReplay).toMatchObject({ ok: false, error: "INVALID_STATE" });

      // Message send replay with same clientId deduplicates cleanly
      const m1 = (await emitWithAck(wsA, "message:send", { to: bob.user.id, ciphertext: "ct1", clientId: "replay-1" }, 8)) as {
        ok: boolean;
        id: string;
      };
      const m2 = (await emitWithAck(wsA, "message:send", { to: bob.user.id, ciphertext: "ct1", clientId: "replay-1" }, 9)) as {
        ok: boolean;
        id: string;
        duplicate?: boolean;
      };
      expect(m1.ok).toBe(true);
      expect(m2.id).toBe(m1.id);
      expect(m2.duplicate).toBe(true);
    } finally {
      await Promise.all([closeWs(wsA), closeWs(wsB), closeWs(wsM)]);
    }
  });

  it("rejects oversized REST payloads and disallowed avatarUrl schemes", async () => {
    const alice = await issueUserAndToken("alice-rest");
    const bigRes = await fetch(`${baseUrl}/api/messages`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${alice.token}` },
      body: JSON.stringify({ receiverId: alice.user.id, ciphertext: "a".repeat(300_000) }),
    });
    expect([413, 500]).toContain(bigRes.status);

    const xssAvatar = await fetch(`${baseUrl}/api/users/me`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${alice.token}` },
      body: JSON.stringify({ avatarUrl: "javascript:alert(1)" }),
    });
    expect(xssAvatar.status).toBe(400);
  });

  it("enforces OTP brute-force lockout and non-enumerating backup restore start", async () => {
    const phone = "+8801911223344";
    await otpService.requestOtp(phone);
    for (let i = 0; i < 3; i += 1) {
      await expect(otpService.verifyOtp(phone, "000000")).rejects.toThrow();
    }
    await expect(otpService.verifyOtp(phone, "000000")).rejects.toThrow(/Too many/);

    // Non-existent phone returns synthetic challenge instead of disclosing absence
    const restore = await backupService.startRestore("+8801999888777");
    expect(restore.challengeId.length).toBe(32);
    expect(restore.nonce.length).toBe(32);
  });

  it("blocks disallowed CORS origins and enforces B2B API key scope", async () => {
    const corsRes = await fetch(`${baseUrl}/api/meta/limits`, {
      headers: { Origin: "https://evil.example" },
    });
    expect(corsRes.headers.get("access-control-allow-origin")).toBeNull();

    const noKey = await fetch(`${baseUrl}/api/b2b/v1/me`);
    expect(noKey.status).toBe(401);
    const badKey = await fetch(`${baseUrl}/api/b2b/v1/me`, {
      headers: { "x-dsaialap-key": "invalid-key-value" },
    });
    expect([401, 503]).toContain(badKey.status);
  });

  it("blocks SSRF destinations in webhook dispatcher", () => {
    expect(isSafeWebhookUrl("http://127.0.0.1:8080/hook")).toBe(false);
    expect(isSafeWebhookUrl("http://169.254.169.254/latest/meta-data/")).toBe(false);
    expect(isSafeWebhookUrl("http://10.0.0.1/internal")).toBe(false);
    expect(isSafeWebhookUrl("http://192.168.1.5/admin")).toBe(false);
    expect(isSafeWebhookUrl("http://[::1]:3000/")).toBe(false);
    expect(isSafeWebhookUrl("http://[::ffff:127.0.0.1]/")).toBe(false);
    expect(isSafeWebhookUrl("https://hooks.example.com/dsaialap")).toBe(true);
  });
});
