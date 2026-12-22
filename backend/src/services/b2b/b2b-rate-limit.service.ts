import { redis } from "../../lib/redis.js";
import { AppError } from "../../lib/http.js";
import type { B2bTenant } from "./b2b-key.service.js";

export type UsageMetric = "requests" | "events" | "sms" | "calls";

export interface TenantUsageSnapshot {
  tenantId: string;
  day: string;
  month: string;
  daily: Record<UsageMetric, number>;
  monthly: Record<UsageMetric, number>;
}

const USAGE_METRICS: UsageMetric[] = ["requests", "events", "sms", "calls"];
const DAY_TTL_SECONDS = 3 * 24 * 60 * 60;
const MONTH_TTL_SECONDS = 40 * 24 * 60 * 60;

export class B2bRateLimitService {
  async consume(tenant: B2bTenant): Promise<{ remaining: number; resetSeconds: number }> {
    const windowSec = 60;
    const key = `b2b:rpm:${tenant.id}`;
    const count = await redis.incr(key);
    if (count === 1) {
      await redis.expire(key, windowSec);
    }
    const ttl = await redis.ttl(key);
    if (count > tenant.rpm) {
      throw new AppError(
        429,
        `B2B rate limit exceeded for ${tenant.tier} tier (${tenant.rpm} rpm)`,
        "B2B_RATE_LIMITED",
      );
    }
    await this.recordUsage(tenant.id, "requests").catch(() => undefined);
    return { remaining: Math.max(tenant.rpm - count, 0), resetSeconds: Math.max(ttl, 1) };
  }

  async recordUsage(tenantId: string, metric: UsageMetric): Promise<void> {
    const iso = new Date().toISOString();
    const day = iso.slice(0, 10);
    const month = iso.slice(0, 7);
    const dayKey = `b2b:usage:d:${tenantId}:${day}:${metric}`;
    const monthKey = `b2b:usage:m:${tenantId}:${month}:${metric}`;
    const [dCount, mCount] = await Promise.all([redis.incr(dayKey), redis.incr(monthKey)]);
    if (dCount === 1) await redis.expire(dayKey, DAY_TTL_SECONDS);
    if (mCount === 1) await redis.expire(monthKey, MONTH_TTL_SECONDS);
  }

  async getUsage(tenantId: string): Promise<TenantUsageSnapshot> {
    const iso = new Date().toISOString();
    const day = iso.slice(0, 10);
    const month = iso.slice(0, 7);
    const daily: Record<UsageMetric, number> = { requests: 0, events: 0, sms: 0, calls: 0 };
    const monthly: Record<UsageMetric, number> = { requests: 0, events: 0, sms: 0, calls: 0 };
    await Promise.all(
      USAGE_METRICS.flatMap((metric) => [
        redis.get(`b2b:usage:d:${tenantId}:${day}:${metric}`).then((v) => {
          daily[metric] = v ? Number.parseInt(v, 10) || 0 : 0;
        }),
        redis.get(`b2b:usage:m:${tenantId}:${month}:${metric}`).then((v) => {
          monthly[metric] = v ? Number.parseInt(v, 10) || 0 : 0;
        }),
      ]),
    );
    return { tenantId, day, month, daily, monthly };
  }
}

export const b2bRateLimitService = new B2bRateLimitService();
