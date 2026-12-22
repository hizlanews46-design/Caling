import { createHmac, timingSafeEqual } from "node:crypto";
import { env } from "../../config/env.js";
import { logger } from "../../lib/logger.js";
import { enqueueWebhook } from "./webhook.queue.js";
import type { B2bTenant } from "./b2b-key.service.js";

export const WEBHOOK_TIMEOUT_MS = 2500;

export interface B2bWebhookEvent {
  type: string;
  occurredAt: string;
  tenantId: string;
  payload: Record<string, unknown>;
}

export interface DispatchOptions {
  queueOnFailure?: boolean;
  secret?: string;
}

export function signWebhookPayload(
  rawBody: string,
  secret: string,
  timestamp: string = Math.floor(Date.now() / 1000).toString(),
): { timestamp: string; signature: string } {
  const mac = createHmac("sha256", secret).update(`${timestamp}.${rawBody}`).digest("hex");
  return { timestamp, signature: `sha256=${mac}` };
}

export function verifyWebhookSignature(
  rawBody: string,
  signatureHeader: string | undefined,
  secret: string,
  timestampHeader: string | undefined,
): boolean {
  if (!signatureHeader || !timestampHeader || !secret) return false;
  const expected = signWebhookPayload(rawBody, secret, timestampHeader).signature;
  const a = Buffer.from(signatureHeader);
  const b = Buffer.from(expected);
  if (a.length !== b.length) return false;
  return timingSafeEqual(a, b);
}

export function isSafeWebhookUrl(rawUrl: string): boolean {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    return false;
  }
  if (parsed.protocol !== "https:" && (env.NODE_ENV === "production" || parsed.protocol !== "http:")) {
    return false;
  }
  const host = parsed.hostname.toLowerCase().replace(/^\[|\]$/g, "");
  if (
    host === "localhost" ||
    host === "127.0.0.1" ||
    host === "::1" ||
    host === "::" ||
    host === "0.0.0.0" ||
    host === "169.254.169.254" ||
    host.endsWith(".internal") ||
    host.endsWith(".local") ||
    /^10\./.test(host) ||
    /^127\./.test(host) ||
    /^169\.254\./.test(host) ||
    /^192\.168\./.test(host) ||
    /^172\.(1[6-9]|2\d|3[01])\./.test(host) ||
    /^fc[0-9a-f]{2}:/.test(host) ||
    /^fd[0-9a-f]{2}:/.test(host) ||
    /^fe[89ab][0-9a-f]:/.test(host) ||
    /^::ffff:/.test(host)
  ) {
    return false;
  }
  return true;
}

export class WebhookDispatcher {
  async deliver(
    event: B2bWebhookEvent,
    webhookUrl: string,
    secret: string = env.B2B_WEBHOOK_SECRET,
  ): Promise<boolean> {
    if (!isSafeWebhookUrl(webhookUrl)) {
      logger.warn({ tenant: event.tenantId }, "b2b webhook rejected unsafe destination URL");
      return false;
    }
    const rawBody = JSON.stringify(event);
    const headers: Record<string, string> = {
      "Content-Type": "application/json",
      "X-Dsaialap-Event": event.type,
      "X-Dsaialap-Tenant": event.tenantId,
    };
    if (secret) {
      const signed = signWebhookPayload(rawBody, secret);
      headers["X-Dsaialap-Timestamp"] = signed.timestamp;
      headers["X-Dsaialap-Signature"] = signed.signature;
    }
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), WEBHOOK_TIMEOUT_MS);
    timer.unref?.();
    try {
      const res = await fetch(webhookUrl, {
        method: "POST",
        headers,
        body: rawBody,
        signal: controller.signal,
      });
      if (!res.ok) {
        logger.warn({ status: res.status, tenant: event.tenantId }, "b2b webhook non-2xx");
        return false;
      }
      return true;
    } catch (err) {
      logger.warn({ err, tenant: event.tenantId }, "b2b webhook dispatch failed");
      return false;
    } finally {
      clearTimeout(timer);
    }
  }

  async dispatch(
    tenant: B2bTenant,
    event: Omit<B2bWebhookEvent, "tenantId" | "occurredAt">,
    options: DispatchOptions = {},
  ): Promise<boolean> {
    if (!tenant.webhookUrl) return false;
    const body: B2bWebhookEvent = {
      type: event.type,
      payload: event.payload,
      tenantId: tenant.id,
      occurredAt: new Date().toISOString(),
    };
    const delivered = await this.deliver(body, tenant.webhookUrl, options.secret);
    if (!delivered && options.queueOnFailure) {
      await enqueueWebhook(body, tenant.webhookUrl);
    }
    return delivered;
  }
}

export const webhookDispatcher = new WebhookDispatcher();
