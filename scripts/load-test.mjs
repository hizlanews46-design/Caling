#!/usr/bin/env node
// Concurrency load test for dsaialap REST + Socket.io signaling + 2-instance bridge.
// Runs in-process against real HTTP + Socket.io servers (with in-memory Prisma/Redis
// fallback) so it executes deterministically without external databases.
// Usage: TARGET_N=100 node scripts/load-test.mjs

import http from "node:http";
import { performance } from "node:perf_hooks";
import { Server } from "socket.io";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const { createApp } = require("../backend/dist/app.js");
const { attachSignaling } = require("../backend/dist/modules/signaling/signaling.gateway.js");
const { createSignalingBridge } = require("../backend/dist/modules/signaling/redis-bridge.js");
const { tokenService } = require("../backend/dist/modules/auth/token.service.js");
const { prisma } = require("../backend/dist/lib/prisma.js");
const { connectPrisma, disconnectPrisma } = require("../backend/dist/lib/prisma.js");
const { connectRedis, disconnectRedis } = require("../backend/dist/lib/redis.js");

const TARGET_N = Math.max(10, Number(process.env.TARGET_N || 100));
const REST_REQUESTS = Math.max(50, Number(process.env.REST_REQUESTS || 200));
const MESSAGES_PER_PAIR = Math.max(2, Number(process.env.MESSAGES_PER_PAIR || 3));

function percentile(values, p) {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const idx = Math.min(sorted.length - 1, Math.ceil((p / 100) * sorted.length) - 1);
  return sorted[Math.max(0, idx)];
}

async function createAuthedUser(index) {
  const phone = `+88017${String(index).padStart(8, "0")}`;
  const user = await prisma.user.create({
    data: {
      phoneNumber: phone,
      publicKey: `pub-key-${index}-000000000000`,
      displayName: `LoadUser ${index}`,
    },
  });
  const session = await prisma.session.create({
    data: {
      userId: user.id,
      refreshToken: `rt-load-${index}-${Date.now()}`,
      deviceId: `dev-load-${index}`,
      ip: "127.0.0.1",
      expiresAt: new Date(Date.now() + 3600_000),
    },
  });
  const token = tokenService.signAccess({
    sub: user.id,
    phone,
    deviceId: `dev-load-${index}`,
    sid: session.id,
  });
  return { userId: user.id, token };
}

function openWsClient(port, token) {
  const started = performance.now();
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${port}/socket.io/?EIO=4&transport=websocket`);
    const timer = setTimeout(() => {
      ws.close();
      reject(new Error("connect_timeout"));
    }, 10_000);

    ws.addEventListener("error", () => {
      clearTimeout(timer);
      reject(new Error("ws_error"));
    });
    ws.addEventListener("message", (evt) => {
      const msg = String(evt.data);
      if (msg.startsWith("0")) {
        ws.send(`40${JSON.stringify({ token })}`);
      } else if (msg.startsWith("40")) {
        clearTimeout(timer);
        resolve({ ws, connectMs: performance.now() - started });
      } else if (msg === "2") {
        ws.send("3");
      }
    });
  });
}

function waitForIncoming(ws, matchClientTag, timeoutMs = 5_000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      ws.removeEventListener("message", onMsg);
      reject(new Error("msg_timeout"));
    }, timeoutMs);
    function onMsg(evt) {
      const raw = String(evt.data);
      if (!raw.startsWith("42")) return;
      const parsed = JSON.parse(raw.slice(2));
      if (parsed[0] === "message:incoming" && parsed[1]?.ciphertext === matchClientTag) {
        clearTimeout(timer);
        ws.removeEventListener("message", onMsg);
        resolve(parsed[1]);
      }
    }
    ws.addEventListener("message", onMsg);
  });
}

async function closeWs(ws) {
  if (ws.readyState === WebSocket.CLOSED) return;
  await new Promise((resolve) => {
    ws.addEventListener("close", resolve, { once: true });
    ws.close();
  });
}

async function main() {
  process.env.LOG_LEVEL = "silent";
  await connectPrisma();
  await connectRedis();

  const app = await createApp();
  const server1 = http.createServer(app);
  const io1 = new Server(server1, {
    pingInterval: 25_000,
    pingTimeout: 20_000,
    maxHttpBufferSize: 1_048_576,
    perMessageDeflate: false,
    allowEIO3: false,
  });
  const bridge1 = await createSignalingBridge(io1, { enabled: true, instanceId: "load-1" });
  attachSignaling(io1, bridge1);

  const server2 = http.createServer();
  const io2 = new Server(server2, {
    pingInterval: 25_000,
    pingTimeout: 20_000,
    maxHttpBufferSize: 1_048_576,
    perMessageDeflate: false,
    allowEIO3: false,
  });
  const bridge2 = await createSignalingBridge(io2, { enabled: true, instanceId: "load-2" });
  attachSignaling(io2, bridge2);

  await new Promise((r) => server1.listen(0, "127.0.0.1", r));
  await new Promise((r) => server2.listen(0, "127.0.0.1", r));
  const port1 = server1.address().port;
  const port2 = server2.address().port;

  const cpuStart = process.cpuUsage();
  const wallStart = performance.now();
  const rssBeforeMb = process.memoryUsage().rss / (1024 * 1024);

  // 1. REST load test against /health and /api/meta/limits
  const restLatencies = [];
  let restErrors = 0;
  const restStart = performance.now();
  await Promise.all(
    Array.from({ length: REST_REQUESTS }, async (_, i) => {
      const path = i % 2 === 0 ? "/health" : "/api/meta/limits";
      const t0 = performance.now();
      try {
        const res = await fetch(`http://127.0.0.1:${port1}${path}`);
        if (res.status !== 200) restErrors += 1;
        await res.arrayBuffer();
      } catch {
        restErrors += 1;
      } finally {
        restLatencies.push(performance.now() - t0);
      }
    }),
  );
  const restDurationSec = (performance.now() - restStart) / 1000;

  // 2. Socket.io ramp to TARGET_N (split evenly across 2 instances)
  const users = await Promise.all(Array.from({ length: TARGET_N }, (_, i) => createAuthedUser(i)));
  const connectTimes = [];
  const sockets = [];
  let connectErrors = 0;

  const batchSize = 25;
  for (let start = 0; start < TARGET_N; start += batchSize) {
    const slice = users.slice(start, start + batchSize);
    const results = await Promise.allSettled(
      slice.map((u, offset) => {
        const idx = start + offset;
        const targetPort = idx % 2 === 0 ? port1 : port2;
        return openWsClient(targetPort, u.token);
      }),
    );
    for (let i = 0; i < results.length; i += 1) {
      const res = results[i];
      if (res.status === "fulfilled") {
        connectTimes.push(res.value.connectMs);
        sockets.push({ idx: start + i, userId: users[start + i].userId, ws: res.value.ws, port: (start + i) % 2 === 0 ? port1 : port2 });
      } else {
        connectErrors += 1;
      }
    }
  }

  // 3. Cross-instance message latency test (even on instance 1 -> odd on instance 2)
  const msgLatencies = [];
  let msgAttempts = 0;
  let msgDelivered = 0;
  let msgErrors = 0;

  const pairs = Math.floor(sockets.length / 2);
  for (let round = 0; round < MESSAGES_PER_PAIR; round += 1) {
    await Promise.all(
      Array.from({ length: pairs }, async (_, p) => {
        const sender = sockets[p * 2];
        const receiver = sockets[p * 2 + 1];
        const tag = `enc-load-r${round}-p${p}`;
        msgAttempts += 1;
        const t0 = performance.now();
        try {
          const recvPromise = waitForIncoming(receiver.ws, tag, 5_000);
          sender.ws.send(
            `42${JSON.stringify([
              "message:send",
              { to: receiver.userId, ciphertext: tag, clientId: `cid-${round}-${p}` },
            ])}`,
          );
          await recvPromise;
          msgDelivered += 1;
          msgLatencies.push(performance.now() - t0);
        } catch {
          msgErrors += 1;
        }
      }),
    );
  }

  const rssAfterMb = process.memoryUsage().rss / (1024 * 1024);
  const cpuEnd = process.cpuUsage(cpuStart);
  const wallSec = (performance.now() - wallStart) / 1000;
  const cpuPctSingleCore = (((cpuEnd.user + cpuEnd.system) / 1e6) / wallSec) * 100;

  // Cleanup
  await Promise.all(sockets.map((s) => closeWs(s.ws)));
  await bridge1.stop();
  await bridge2.stop();
  await new Promise((r) => io1.close(r));
  await new Promise((r) => io2.close(r));
  await new Promise((r) => server1.close(r));
  await new Promise((r) => server2.close(r));
  await disconnectPrisma();
  await disconnectRedis();

  const totalOps = REST_REQUESTS + TARGET_N + msgAttempts;
  const totalErrors = restErrors + connectErrors + msgErrors;
  const errorRatePct = (totalErrors / totalOps) * 100;
  const crossInstancePct = msgAttempts > 0 ? (msgDelivered / msgAttempts) * 100 : 0;

  const summary = {
    targetN: TARGET_N,
    instances: 2,
    rest: {
      requests: REST_REQUESTS,
      rps: Number((REST_REQUESTS / restDurationSec).toFixed(1)),
      p50Ms: Number(percentile(restLatencies, 50).toFixed(2)),
      p95Ms: Number(percentile(restLatencies, 95).toFixed(2)),
      p99Ms: Number(percentile(restLatencies, 99).toFixed(2)),
      errors: restErrors,
    },
    socketio: {
      connected: sockets.length,
      connectErrors,
      connectP50Ms: Number(percentile(connectTimes, 50).toFixed(2)),
      connectP95Ms: Number(percentile(connectTimes, 95).toFixed(2)),
      connectP99Ms: Number(percentile(connectTimes, 99).toFixed(2)),
    },
    messaging: {
      attempts: msgAttempts,
      delivered: msgDelivered,
      errors: msgErrors,
      crossInstanceDeliveryPct: Number(crossInstancePct.toFixed(2)),
      latencyP50Ms: Number(percentile(msgLatencies, 50).toFixed(2)),
      latencyP95Ms: Number(percentile(msgLatencies, 95).toFixed(2)),
      latencyP99Ms: Number(percentile(msgLatencies, 99).toFixed(2)),
    },
    resources: {
      rssBeforeMb: Number(rssBeforeMb.toFixed(2)),
      rssAfterMb: Number(rssAfterMb.toFixed(2)),
      cpuPctOneCore: Number(cpuPctSingleCore.toFixed(1)),
      wallSec: Number(wallSec.toFixed(2)),
      errorRatePct: Number(errorRatePct.toFixed(3)),
    },
  };

  console.log(JSON.stringify(summary, null, 2));

  const failed = [];
  if (summary.messaging.latencyP95Ms >= 300) failed.push(`p95 message latency ${summary.messaging.latencyP95Ms}ms >= 300ms`);
  if (summary.resources.errorRatePct >= 1) failed.push(`error rate ${summary.resources.errorRatePct}% >= 1%`);
  if (summary.resources.rssAfterMb >= 400) failed.push(`RSS ${summary.resources.rssAfterMb}MB >= 400MB`);
  if (summary.messaging.crossInstanceDeliveryPct < 100) failed.push(`2-instance delivery ${summary.messaging.crossInstanceDeliveryPct}% < 100%`);

  if (failed.length > 0) {
    console.error("LOAD TEST FAILED:", failed.join("; "));
    process.exit(1);
  }
  console.log("LOAD TEST PASSED ALL THRESHOLDS");
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
