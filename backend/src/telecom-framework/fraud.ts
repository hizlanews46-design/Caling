// FraudControlService (§10.8, §10.11).
// Enforces per-user velocity, per-destination burst cap, concurrent-call cap,
// max duration, and daily spend budget. All alerts use redacted destinations.

import type { TelecomDeploymentProfile } from "./profile.js";
import { redactDestination } from "./redaction.js";
import { TelecomError } from "./types.js";

export interface FraudAlert {
  rule: string;
  userId: string;
  destination: string;
  at: string;
}

export class FraudControlService {
  private readonly userCalls = new Map<string, number[]>();
  private readonly destCalls = new Map<string, number[]>();
  private readonly activeCalls = new Map<string, Set<string>>();
  private readonly dailySpendMicros = new Map<string, number>();
  private readonly alerts: FraudAlert[] = [];

  checkAndReserve(params: {
    userId: string;
    callId: string;
    destination: string;
    profile: TelecomDeploymentProfile;
    estimatedCostMicros?: number;
    nowMs?: number;
  }): void {
    const now = params.nowMs ?? Date.now();
    const windowStart = now - 60_000;

    // Concurrent-call limit
    const active = this.activeCalls.get(params.userId) ?? new Set<string>();
    if (active.size >= params.profile.maxConcurrentCalls) {
      this.recordAlert("concurrent_call_limit", params.userId, params.destination, now);
      throw new TelecomError(
        "TELECOM_CONCURRENCY_LIMIT",
        `Concurrent call limit reached (${params.profile.maxConcurrentCalls}).`,
        429,
      );
    }

    // Per-user velocity limit
    const recentUser = (this.userCalls.get(params.userId) ?? []).filter((t) => t > windowStart);
    if (recentUser.length >= params.profile.rateLimitPerMinute) {
      this.recordAlert("user_velocity_limit", params.userId, params.destination, now);
      throw new TelecomError(
        "TELECOM_RATE_LIMIT",
        `Call velocity limit exceeded (${params.profile.rateLimitPerMinute}/min).`,
        429,
      );
    }

    // Per-destination burst protection
    const destKey = `${params.userId}:${params.destination}`;
    const recentDest = (this.destCalls.get(destKey) ?? []).filter((t) => t > windowStart);
    if (recentDest.length >= params.profile.destinationVelocityPerMinute) {
      this.recordAlert("destination_burst_limit", params.userId, params.destination, now);
      throw new TelecomError(
        "TELECOM_DEST_VELOCITY",
        "Too many calls to this destination in a short window.",
        429,
      );
    }

    // Daily spend budget (only enforced when > 0 or cost > 0)
    const estCost = params.estimatedCostMicros ?? 0;
    const dayKey = `${params.userId}:${new Date(now).toISOString().slice(0, 10)}`;
    const spent = this.dailySpendMicros.get(dayKey) ?? 0;
    if (
      params.profile.maxSpendMicrosPerDay > 0 &&
      spent + estCost > params.profile.maxSpendMicrosPerDay
    ) {
      this.recordAlert("daily_spend_cap", params.userId, params.destination, now);
      throw new TelecomError(
        "TELECOM_SPEND_CAP",
        "Daily telecom spend limit reached.",
        429,
      );
    }

    recentUser.push(now);
    recentDest.push(now);
    this.userCalls.set(params.userId, recentUser);
    this.destCalls.set(destKey, recentDest);
    active.add(params.callId);
    this.activeCalls.set(params.userId, active);
    if (estCost > 0) {
      this.dailySpendMicros.set(dayKey, spent + estCost);
    }
  }

  releaseCall(userId: string, callId: string): void {
    const active = this.activeCalls.get(userId);
    if (!active) return;
    active.delete(callId);
    if (active.size === 0) this.activeCalls.delete(userId);
  }

  getActiveCallCount(userId: string): number {
    return this.activeCalls.get(userId)?.size ?? 0;
  }

  getAlerts(): FraudAlert[] {
    return [...this.alerts];
  }

  enforceDuration(durationSec: number, profile: TelecomDeploymentProfile): {
    exceeded: boolean;
    cappedDurationSec: number;
  } {
    if (durationSec >= profile.maxDurationSec) {
      return { exceeded: true, cappedDurationSec: profile.maxDurationSec };
    }
    return { exceeded: false, cappedDurationSec: durationSec };
  }

  private recordAlert(rule: string, userId: string, destination: string, nowMs: number): void {
    this.alerts.push({
      rule,
      userId,
      destination: redactDestination(destination),
      at: new Date(nowMs).toISOString(),
    });
    if (this.alerts.length > 500) this.alerts.shift();
  }
}
