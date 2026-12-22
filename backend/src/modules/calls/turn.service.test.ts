import { createHmac } from "node:crypto";
import { buildIceConfig } from "./turn.service.js";

describe("buildIceConfig", () => {
  it("returns STUN-only when TURN secret or URLs are missing", () => {
    const cfg = buildIceConfig("user-123", {
      stunUrls: ["stun:stun.l.google.com:19302"],
      turnUrls: [],
      turnSecret: "",
      ttlSeconds: 3600,
      nowSeconds: 1_700_000_000,
    });
    expect(cfg.turnConfigured).toBe(false);
    expect(cfg.iceServers).toEqual([{ urls: ["stun:stun.l.google.com:19302"] }]);
  });

  it("issues short-lived coturn HMAC-SHA1 credentials when configured", () => {
    const secret = "test-turn-secret-only";
    const now = 1_700_000_000;
    const cfg = buildIceConfig("user-abc", {
      stunUrls: ["stun:stun.example.com:3478"],
      turnUrls: [
        "turn:turn.example.com:3478?transport=udp",
        "turns:turn.example.com:5349?transport=tcp",
      ],
      turnSecret: secret,
      ttlSeconds: 600,
      nowSeconds: now,
    });
    expect(cfg.turnConfigured).toBe(true);
    expect(cfg.ttlSeconds).toBe(600);
    expect(cfg.iceServers).toHaveLength(2);
    const turn = cfg.iceServers[1];
    expect(turn.urls).toEqual([
      "turn:turn.example.com:3478?transport=udp",
      "turns:turn.example.com:5349?transport=tcp",
    ]);
    // coturn REST API scheme: username = "<unix-expiry>:<userId>", password = base64(HMAC-SHA1(secret, username))
    expect(turn.username).toMatch(/^\d+:user-abc$/);
    expect(turn.username).toBe(`${now + 600}:user-abc`);
    const expiry = Number(turn.username!.split(":")[0]);
    expect(expiry).toBe(now + 600);
    const expected = createHmac("sha1", secret).update(turn.username!).digest("base64");
    expect(turn.credential).toBe(expected);
  });

  it("omits TURN entry when URLs are set but static auth secret is empty", () => {
    const cfg = buildIceConfig("user-no-secret", {
      stunUrls: ["stun:stun.example.com:3478"],
      turnUrls: ["turn:turn.example.com:3478?transport=udp"],
      turnSecret: "",
      ttlSeconds: 300,
      nowSeconds: 1_700_000_000,
    });
    expect(cfg.turnConfigured).toBe(false);
    expect(cfg.iceServers).toHaveLength(1);
    expect(cfg.iceServers[0].username).toBeUndefined();
    expect(cfg.iceServers[0].credential).toBeUndefined();
  });
});
