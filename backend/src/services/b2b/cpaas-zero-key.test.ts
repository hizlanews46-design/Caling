import { afterAll, beforeAll, describe, expect, it } from "@jest/globals";
import { connectPrisma, disconnectPrisma } from "../../lib/prisma.js";
import { connectRedis, disconnectRedis } from "../../lib/redis.js";
import {
  isSafeWebhookUrl,
  signWebhookPayload,
  verifyWebhookSignature,
} from "./webhook.dispatcher.js";
import { b2bKeyService, TIER_RPM } from "./b2b-key.service.js";
import { b2bRateLimitService } from "./b2b-rate-limit.service.js";
import { cpaasKeyService } from "../../modules/cpaas/cpaas-key.service.js";
import { mockTelephonyProvider } from "../telecom/mock.provider.js";
import { FailoverProvider, MockSmsProvider } from "../telecom/sms_gateway.service.js";

describe("Zero-paid-keys B2B & CPaaS layer", () => {
  beforeAll(async () => {
    await connectPrisma();
    await connectRedis();
  });

  afterAll(async () => {
    await disconnectPrisma();
    await disconnectRedis();
  });
  it("signs and verifies webhook payloads with HMAC-SHA256", () => {
    const body = JSON.stringify({ type: "b2b.webhook.test", payload: { ping: true } });
    const secret = "test-webhook-secret-placeholder";
    const { timestamp, signature } = signWebhookPayload(body, secret, "1700000000");

    expect(signature).toMatch(/^sha256=[0-9a-f]{64}$/);
    expect(verifyWebhookSignature(body, signature, secret, timestamp)).toBe(true);
    expect(verifyWebhookSignature(body + " ", signature, secret, timestamp)).toBe(false);
    expect(verifyWebhookSignature(body, signature, "wrong-secret", timestamp)).toBe(false);
    expect(verifyWebhookSignature(body, signature, secret, undefined)).toBe(false);
  });

  it("blocks unsafe loopback, link-local, private, and non-HTTP webhook URLs", () => {
    expect(isSafeWebhookUrl("https://hooks.example.com/dsaialap")).toBe(true);
    expect(isSafeWebhookUrl("http://127.0.0.1:8080/hook")).toBe(false);
    expect(isSafeWebhookUrl("http://localhost/hook")).toBe(false);
    expect(isSafeWebhookUrl("http://169.254.169.254/latest/meta-data/")).toBe(false);
    expect(isSafeWebhookUrl("http://10.0.0.5/internal")).toBe(false);
    expect(isSafeWebhookUrl("http://192.168.1.10/hook")).toBe(false);
    expect(isSafeWebhookUrl("file:///etc/passwd")).toBe(false);
    expect(isSafeWebhookUrl("not-a-url")).toBe(false);
  });

  it("tracks per-key daily and monthly usage counters in Redis/mock", async () => {
    const tenantId = `usage-test-${Date.now()}`;
    await b2bRateLimitService.recordUsage(tenantId, "requests");
    await b2bRateLimitService.recordUsage(tenantId, "events");
    await b2bRateLimitService.recordUsage(tenantId, "sms");
    await b2bRateLimitService.recordUsage(tenantId, "calls");
    const usage = await b2bRateLimitService.getUsage(tenantId);

    expect(usage.daily.requests).toBe(1);
    expect(usage.daily.events).toBe(1);
    expect(usage.daily.sms).toBe(1);
    expect(usage.daily.calls).toBe(1);
    expect(usage.monthly.requests).toBe(1);
  });

  it("issues DB-hashed self-service keys, authenticates them, and rejects after revocation", async () => {
    const issued = await cpaasKeyService.issue("sandbox-tenant::owner:user-123");
    const tenant = await b2bKeyService.verifyAsync(issued.raw);

    expect(tenant.source).toBe("db");
    expect(tenant.name).toBe("sandbox-tenant");
    expect(tenant.rpm).toBe(TIER_RPM.starter);

    await cpaasKeyService.revoke(issued.id);
    await expect(b2bKeyService.verifyAsync(issued.raw)).rejects.toThrow("revoked");
  });

  it("runs voice and SMS through mock drivers without paid carrier credentials", async () => {
    const call = await mockTelephonyProvider.createOutboundCall({
      to: "+8801700000000",
      from: "+8801800000000",
    });
    expect(call.callSid.startsWith("mock_")).toBe(true);
    expect(call.status).toBe("QUEUED");

    const liveStatus = await mockTelephonyProvider.getCallStatus(call.callSid);
    expect(liveStatus.status).toBe("QUEUED");

    await mockTelephonyProvider.endCall(call.callSid);
    const ended = await mockTelephonyProvider.getCallStatus(call.callSid);
    expect(ended.status).toBe("CANCELED");

    const sms = await new MockSmsProvider().send({
      to: "+8801700000000",
      body: "test",
      consentFlag: false,
      refId: "ref-1",
    });
    expect(sms.providerId).toBe("MOCK");
    expect(sms.accepted).toBe(true);

    const routed = await new FailoverProvider().send({
      to: "+8801700000000",
      body: "routed test",
      consentFlag: false,
      refId: "ref-2",
    });
    expect(routed.providerId).toBe("MOCK");
    expect(routed.accepted).toBe(true);
  });
});
