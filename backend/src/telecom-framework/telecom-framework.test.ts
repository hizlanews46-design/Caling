import { describe, expect, it } from "@jest/globals";
import {
  CarrierTelecomAdapter,
  DisabledTelecomAdapter,
  LocalLabTelecomAdapter,
  PrivateSipTelecomAdapter,
  TelecomAdapterFactory,
} from "./adapters.js";
import { CallDetailRecordService } from "./cdr.js";
import { SipCredentialProvider } from "./credentials.js";
import { FraudControlService } from "./fraud.js";
import { NumberMappingService } from "./number-mapping.js";
import { TelecomPolicyEngine } from "./policy.js";
import {
  createDisabledProfile,
  createLocalLabProfile,
  createPrivatePbxProfile,
  parseTelecomProfile,
} from "./profile.js";
import { redactDestination, redactPhone, redactSipUri } from "./redaction.js";
import { createTelecomRuntime } from "./telecom.routes.js";
import type { TelecomCallEvent } from "./types.js";

describe("Slice 10 — Modular Telecom Framework", () => {
  it("selects adapters strictly from validated deployment profiles and defaults to disabled", () => {
    const disabledRt = createTelecomRuntime(createDisabledProfile());
    expect(disabledRt.adapter).toBeInstanceOf(DisabledTelecomAdapter);
    expect(disabledRt.adapter.isAvailable()).toBe(false);

    const labRt = createTelecomRuntime(createLocalLabProfile());
    expect(labRt.adapter).toBeInstanceOf(LocalLabTelecomAdapter);
    expect(labRt.adapter.isAvailable()).toBe(true);

    const pbxRt = createTelecomRuntime(createPrivatePbxProfile("sips:pbx.org.internal:5061"));
    expect(pbxRt.adapter).toBeInstanceOf(PrivateSipTelecomAdapter);
    expect(pbxRt.adapter.isAvailable()).toBe(true);

    const unconfiguredCarrierProfile = parseTelecomProfile({
      deploymentId: "carrier-empty",
      mode: "carrier-sandbox",
      enabled: true,
      transport: "tls",
      mediaPolicy: "srtp-required",
      carrier: {
        pluginId: "",
        trunkHost: "",
        assignedNumbers: [],
        credentialsConfigured: false,
        sessionTimerSec: 1800,
      },
    });
    const carrierRt = createTelecomRuntime(unconfiguredCarrierProfile);
    expect(carrierRt.adapter).toBeInstanceOf(CarrierTelecomAdapter);
    // Carrier mode fails closed when trunk, number, or credentials are absent.
    expect(carrierRt.adapter.isAvailable()).toBe(false);
    expect(carrierRt.adapter.capabilities().pstnOutbound).toBe(false);
  });

  it("rejects insecure profile configurations (open auth outside lab, non-TLS carrier, RTP production)", () => {
    expect(() =>
      parseTelecomProfile({
        mode: "private-pbx",
        enabled: true,
        authMethod: "none",
      }),
    ).toThrow();

    expect(() =>
      parseTelecomProfile({
        mode: "carrier-sandbox",
        enabled: true,
        transport: "udp",
      }),
    ).toThrow();

    expect(() =>
      parseTelecomProfile({
        mode: "carrier-production",
        enabled: true,
        transport: "tls",
        mediaPolicy: "rtp",
      }),
    ).toThrow();
  });

  it("enforces fail-closed policy: disabled mode, unauthorized destination, caller-ID, emergency, and no silent E2EE reroute", () => {
    const disabledPolicy = new TelecomPolicyEngine(createDisabledProfile());
    expect(disabledPolicy.evaluate({ target: "1002" }).code).toBe("TELECOM_NOT_CONFIGURED");

    const labProfile = {
      ...createLocalLabProfile(),
      emergencyNumbers: ["999", "112"],
      emergencyRoutingEnabled: false,
    };
    const labPolicy = new TelecomPolicyEngine(labProfile);

    expect(labPolicy.evaluate({ target: "1002", callerId: "1001" }).allowed).toBe(true);
    expect(labPolicy.evaluate({ target: "+8801700000000" }).code).toBe("TELECOM_DESTINATION_FORBIDDEN");
    expect(labPolicy.evaluate({ target: "1002", callerId: "9999" }).code).toBe("TELECOM_CALLER_ID_FORBIDDEN");
    expect(labPolicy.evaluate({ target: "999" }).code).toBe("TELECOM_EMERGENCY_DISABLED");
    expect(
      labPolicy.evaluate({ target: "1002", originatedAsE2eeAppCall: true }).code,
    ).toBe("TELECOM_NO_SILENT_REROUTE");
  });

  it("separates app user, multiple devices, SIP address, extension, optional public number, and audits reassignment/revocation", () => {
    const numbers = new NumberMappingService();
    const first = numbers.assignIdentity({
      appUserId: "user-a",
      deviceId: "dev-1",
      deploymentId: "local-lab",
      preferredExtension: "1001",
    });
    const secondDev = numbers.assignIdentity({
      appUserId: "user-a",
      deviceId: "dev-2",
      deploymentId: "local-lab",
    });
    expect(secondDev.deviceIds).toEqual(["dev-1", "dev-2"]);
    expect(first.sipAddress).toBe("sip:1001@lab.internal");

    numbers.assignIdentity({
      appUserId: "user-a",
      deviceId: "dev-2",
      deploymentId: "local-lab",
      preferredExtension: "1005",
      publicNumber: "+15550001005",
      actor: "admin",
    });
    expect(numbers.resolveExtension("1001")).toBeNull();
    expect(numbers.resolveExtension("1005")?.appUserId).toBe("user-a");
    expect(numbers.resolvePublicNumber("+15550001005")?.appUserId).toBe("user-a");

    expect(numbers.revokeDevice("user-a", "dev-1", "user-a")).toBe(true);
    expect(numbers.isDeviceRevoked("user-a", "dev-1")).toBe(true);
    expect(numbers.isDeviceRevoked("user-a", "dev-2")).toBe(false);
    expect(numbers.getAuditLog().map((e) => e.action)).toEqual([
      "identity.assigned",
      "extension.reassigned",
      "device.revoked",
    ]);
  });

  it("issues short-lived tokens, blocks replay, rejects revoked devices, and supports credential rotation", () => {
    const numbers = new NumberMappingService();
    numbers.assignIdentity({ appUserId: "user-1", deviceId: "dev-1", deploymentId: "local-lab" });
    const creds = new SipCredentialProvider("initial-signing-secret-123456", {
      isRevokedDevice: (u, d) => numbers.isDeviceRevoked(u, d),
    });

    const issued = creds.issueCallToken({
      appUserId: "user-1",
      deviceId: "dev-1",
      sipAddress: "sip:1001@lab.internal",
      destination: "1002",
      mode: "local-lab",
      nowSec: 1000,
      ttlSec: 60,
    });
    const claims = creds.verifyCallToken(issued.token, {
      expectedDestination: "1002",
      nowSec: 1010,
    });
    expect(claims.sub).toBe("user-1");

    // Replay rejected immediately
    expect(() =>
      creds.verifyCallToken(issued.token, { expectedDestination: "1002", nowSec: 1011 }),
    ).toThrow("replay");

    // Key rotation retires old key
    const issuedBeforeRotate = creds.issueCallToken({
      appUserId: "user-1",
      deviceId: "dev-1",
      sipAddress: "sip:1001@lab.internal",
      destination: "1002",
      mode: "local-lab",
      nowSec: 1000,
    });
    creds.rotateKey("rotated-signing-secret-654321", true);
    expect(() => creds.verifyCallToken(issuedBeforeRotate.token, { nowSec: 1005 })).toThrow("retired");

    // Revoked device cannot get or use tokens
    numbers.revokeDevice("user-1", "dev-1");
    expect(() =>
      creds.issueCallToken({
        appUserId: "user-1",
        deviceId: "dev-1",
        sipAddress: "sip:1001@lab.internal",
        destination: "1002",
        mode: "local-lab",
      }),
    ).toThrow("revoked");
  });

  it("handles app->ext, ext->app, ext->ext states, busy/unavailable/reject/timeout, duplicate events, and PBX restart recovery", async () => {
    const rt = createTelecomRuntime(createLocalLabProfile());
    const events: TelecomCallEvent[] = [];
    const off = rt.adapter.observeCallState((e) => events.push(e));
    const lab = rt.adapter as LocalLabTelecomAdapter;

    const issue = (dest: string) =>
      rt.credentials.issueCallToken({
        appUserId: "u1",
        deviceId: "d1",
        sipAddress: "sip:1001@lab.internal",
        destination: dest,
        mode: "local-lab",
      }).token;

    // 1. Outgoing answer -> hangup
    const call = await lab.dial(
      { target: "1002", callerId: "1001", direction: "outbound" },
      { appUserId: "u1", deviceId: "d1", authorizationToken: issue("1002") },
    );
    expect(call.label).toBe("Telecom Call");
    await lab.answer(call.callId);
    const ended = await lab.hangup(call.callId);
    expect(ended.state).toBe("ended");

    // 2. Incoming reject
    const incoming = await lab.dial(
      { target: "1001", callerId: "1002", direction: "inbound" },
      { appUserId: "u1", deviceId: "d1", authorizationToken: issue("1001") },
    );
    expect((await lab.reject(incoming.callId)).state).toBe("rejected");

    // 3. Busy / unavailable / timeout
    expect(
      (
        await lab.dial(
          { target: "1002" },
          { appUserId: "u1", deviceId: "d1", authorizationToken: issue("1002"), simulatedOutcome: "busy" },
        )
      ).state,
    ).toBe("busy");
    expect(
      (
        await lab.dial(
          { target: "1002" },
          { appUserId: "u1", deviceId: "d1", authorizationToken: issue("1002"), simulatedOutcome: "unavailable" },
        )
      ).state,
    ).toBe("unavailable");
    expect(
      (
        await lab.dial(
          { target: "1002" },
          { appUserId: "u1", deviceId: "d1", authorizationToken: issue("1002"), simulatedOutcome: "timeout" },
        )
      ).state,
    ).toBe("timeout");

    // 4. Duplicate SIP event ignored + PBX restart cleanly recovers in-flight calls
    const active = await lab.dial(
      { target: "1002" },
      { appUserId: "u1", deviceId: "d1", authorizationToken: issue("1002") },
    );
    expect(lab.ingestExternalEvent("evt-1", active.callId, "ringing", 180)).toBe(true);
    expect(lab.ingestExternalEvent("evt-1", active.callId, "ringing", 180)).toBe(false);
    const restart = lab.simulateServiceRestart();
    expect(restart.recoveredCalls).toBe(1);
    expect(rt.fraud.getActiveCallCount("u1")).toBe(0);

    off();
    expect(events.length).toBeGreaterThan(5);
  });

  it("enforces concurrent-call cap, velocity, duration cap, and spend cap in FraudControlService", () => {
    const profile = parseTelecomProfile({
      ...createLocalLabProfile(),
      maxConcurrentCalls: 1,
      rateLimitPerMinute: 2,
      destinationVelocityPerMinute: 2,
      maxDurationSec: 60,
      maxSpendMicrosPerDay: 500,
    });
    const fraud = new FraudControlService();
    fraud.checkAndReserve({ userId: "u1", callId: "c1", destination: "1002", profile, estimatedCostMicros: 300, nowMs: 1000 });
    expect(() =>
      fraud.checkAndReserve({ userId: "u1", callId: "c2", destination: "1002", profile, nowMs: 1500 }),
    ).toThrow("Concurrent");
    fraud.releaseCall("u1", "c1");

    expect(() =>
      fraud.checkAndReserve({ userId: "u1", callId: "c3", destination: "1002", profile, estimatedCostMicros: 300, nowMs: 2000 }),
    ).toThrow("spend");
    expect(fraud.enforceDuration(120, profile)).toEqual({ exceeded: true, cappedDurationSec: 60 });
    expect(fraud.getAlerts()[0].destination).toBe("ext:1**2");
  });

  it("stores encrypted minimized CDRs without plaintext numbers, blocks duplicates, and redacts summaries", () => {
    const cdr = new CallDetailRecordService("cdr-encryption-secret-123456");
    const inserted = cdr.record({
      callId: "call-1",
      appUserId: "u1",
      mode: "private-pbx",
      direction: "outbound",
      destination: "+8801712345678",
      callerId: "+8801812345678",
      state: "ended",
      durationSec: 42,
      startedAt: "2026-12-20T10:00:00.000Z",
      endedAt: "2026-12-20T10:00:42.000Z",
    });
    expect(inserted).toBe(true);
    // Replay rejected
    expect(
      cdr.record({
        callId: "call-1",
        appUserId: "u1",
        mode: "private-pbx",
        direction: "outbound",
        destination: "+8801712345678",
        state: "ended",
        durationSec: 99,
        startedAt: "2026-12-20T10:00:00.000Z",
        endedAt: "2026-12-20T10:01:39.000Z",
      }),
    ).toBe(false);

    const envelope = cdr.getEnvelope("call-1")!;
    expect(envelope.encryptedPayload).not.toContain("1712345678");
    const summary = cdr.listRedactedForUser("u1")[0];
    expect(summary.destinationRedacted).toBe(redactDestination("+8801712345678"));
    expect(redactPhone("+8801712345678")).toBe("+88****78");
    expect(redactSipUri("sip:alice123@pbx.internal")).toBe("sip:a***3@pbx.internal");

    cdr.reconcile("call-1", 250);
    expect(cdr.listRedactedForUser("u1")[0].costMicros).toBe(250);
    expect(cdr.purgeOlderThan(1, new Date("2026-12-25T00:00:00.000Z").getTime())).toBe(1);
  });

  it("enforces v2 salted AES-256-GCM envelope validation and rejects truncated tags, bad IVs, and tampered ciphertexts", () => {
    const secret = "cdr-hardened-secret-minimum-16-chars";
    const cdr = new CallDetailRecordService(secret);
    cdr.record({
      callId: "cdr-v2-1",
      appUserId: "u1",
      mode: "private-pbx",
      direction: "outbound",
      destination: "+8801711112222",
      state: "ended",
      durationSec: 12,
      startedAt: "2026-12-20T10:00:00.000Z",
      endedAt: "2026-12-20T10:00:12.000Z",
    });
    const env = cdr.getEnvelope("cdr-v2-1")!;
    expect(env.encryptedPayload.startsWith("v2:")).toBe(true);
    const parts = env.encryptedPayload.split(":");
    expect(parts.length).toBe(5);

    // Truncated auth tag rejected
    const truncatedTagEnv = { ...env, encryptedPayload: `${parts[0]}:${parts[1]}:${parts[2]}:${Buffer.alloc(8).toString("base64")}:${parts[4]}` };
    (cdr as unknown as { rows: Map<string, typeof env> }).rows.set("bad-tag", truncatedTagEnv);
    expect(() => cdr.listRedactedForUser("u1")).toThrow(/tag length/i);
    (cdr as unknown as { rows: Map<string, typeof env> }).rows.delete("bad-tag");

    // Wrong IV length rejected
    const badIvEnv = { ...env, encryptedPayload: `${parts[0]}:${parts[1]}:${Buffer.alloc(8).toString("base64")}:${parts[3]}:${parts[4]}` };
    (cdr as unknown as { rows: Map<string, typeof env> }).rows.set("bad-iv", badIvEnv);
    expect(() => cdr.listRedactedForUser("u1")).toThrow(/IV length/i);
    (cdr as unknown as { rows: Map<string, typeof env> }).rows.delete("bad-iv");

    // Tampered ciphertext rejected by GCM auth tag check
    const rawCt = Buffer.from(parts[4], "base64");
    rawCt[0] ^= 0xff;
    const tamperedEnv = { ...env, encryptedPayload: `${parts[0]}:${parts[1]}:${parts[2]}:${parts[3]}:${rawCt.toString("base64")}` };
    (cdr as unknown as { rows: Map<string, typeof env> }).rows.set("tampered", tamperedEnv);
    expect(() => cdr.listRedactedForUser("u1")).toThrow();
    (cdr as unknown as { rows: Map<string, typeof env> }).rows.delete("tampered");

    // Malformed envelope rejected
    const malformedEnv = { ...env, encryptedPayload: "not:valid" };
    (cdr as unknown as { rows: Map<string, typeof env> }).rows.set("malformed", malformedEnv);
    expect(() => cdr.listRedactedForUser("u1")).toThrow(/structure/i);
  });

  it("rejects oversized arrays and records in TelecomDeploymentProfile schema", () => {
    expect(() =>
      parseTelecomProfile({
        mode: "local-lab",
        allowedDestinationPatterns: Array.from({ length: 65 }, (_, i) => `^10${i}$`),
      }),
    ).toThrow();
    expect(() =>
      parseTelecomProfile({
        mode: "local-lab",
        emergencyNumbers: Array.from({ length: 33 }, (_, i) => `${100 + i}`),
      }),
    ).toThrow();
    expect(() =>
      parseTelecomProfile({
        mode: "local-lab",
        carrier: { assignedNumbers: Array.from({ length: 201 }, (_, i) => `+1555000${i}`) },
      }),
    ).toThrow();
  });

  it("keeps core DisabledTelecomAdapter fail-closed when telecom is removed/disabled", async () => {
    const adapter = TelecomAdapterFactory.create({
      profile: createDisabledProfile(),
      policy: new TelecomPolicyEngine(createDisabledProfile()),
      credentials: new SipCredentialProvider(),
      fraud: new FraudControlService(),
      cdr: new CallDetailRecordService(),
    });
    await expect(
      adapter.dial({ target: "1002" }, { appUserId: "u1", deviceId: "d1", authorizationToken: "x" }),
    ).rejects.toThrow("Telecom Not Configured");
  });
});
