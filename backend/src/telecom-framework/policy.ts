// TelecomPolicyEngine (§10.7, §10.8, G5).
// Fail-closed evaluation of deployment profile, destination authorization,
// caller-ID authorization, emergency-route gating, and no-silent-reroute rule.

import type { TelecomDeploymentProfile } from "./profile.js";
import { TelecomError, type TelecomDestination } from "./types.js";

export interface PolicyEvaluationResult {
  allowed: boolean;
  reason?: string;
  code?: string;
  maxDurationSec: number;
  isEmergency: boolean;
}

export class TelecomPolicyEngine {
  constructor(private profile: TelecomDeploymentProfile) {}

  getProfile(): TelecomDeploymentProfile {
    return this.profile;
  }

  setProfile(next: TelecomDeploymentProfile): void {
    this.profile = next;
  }

  evaluate(dest: TelecomDestination): PolicyEvaluationResult {
    // §10.7 / G5: Never silently reroute an encrypted app-to-app call over PSTN/SIP.
    if (dest.originatedAsE2eeAppCall) {
      return {
        allowed: false,
        code: "TELECOM_NO_SILENT_REROUTE",
        reason: "Encrypted app-to-app calls cannot be silently rerouted to telecom.",
        maxDurationSec: 0,
        isEmergency: false,
      };
    }

    if (!this.profile.enabled || this.profile.mode === "disabled") {
      return {
        allowed: false,
        code: "TELECOM_NOT_CONFIGURED",
        reason: "Telecom Not Configured",
        maxDurationSec: 0,
        isEmergency: false,
      };
    }

    const target = dest.target.trim();
    if (!target || target.length > 128) {
      return {
        allowed: false,
        code: "TELECOM_INVALID_DESTINATION",
        reason: "Destination is empty or invalid.",
        maxDurationSec: 0,
        isEmergency: false,
      };
    }

    // Block emergency routes unless explicitly enabled and listed in the profile.
    const isEmergency = this.profile.emergencyNumbers.includes(target);
    if (isEmergency && !this.profile.emergencyRoutingEnabled) {
      return {
        allowed: false,
        code: "TELECOM_EMERGENCY_DISABLED",
        reason: "Emergency routing is disabled on this deployment profile.",
        maxDurationSec: 0,
        isEmergency: true,
      };
    }

    // Carrier profiles require trunk + credentials + assigned number (fail closed).
    if (
      (this.profile.mode === "carrier-sandbox" || this.profile.mode === "carrier-production") &&
      (!this.profile.carrier?.trunkHost ||
        !this.profile.carrier?.credentialsConfigured ||
        this.profile.carrier.assignedNumbers.length === 0)
    ) {
      return {
        allowed: false,
        code: "TELECOM_CARRIER_UNCONFIGURED",
        reason: "Carrier trunk, assigned number, or credentials are absent.",
        maxDurationSec: 0,
        isEmergency,
      };
    }

    // Fail closed if no destination allowlist is configured (prevents open SIP relay).
    if (this.profile.allowedDestinationPatterns.length === 0 && !isEmergency) {
      return {
        allowed: false,
        code: "TELECOM_DESTINATION_FORBIDDEN",
        reason: "No destination allowlist configured (open relay prevented).",
        maxDurationSec: 0,
        isEmergency,
      };
    }

    const destinationAllowed =
      isEmergency ||
      this.profile.allowedDestinationPatterns.some((pattern) => {
        try {
          return new RegExp(pattern).test(target);
        } catch {
          return false;
        }
      });

    if (!destinationAllowed) {
      return {
        allowed: false,
        code: "TELECOM_DESTINATION_FORBIDDEN",
        reason: "Destination is not authorized by the active deployment profile.",
        maxDurationSec: 0,
        isEmergency,
      };
    }

    // Caller-ID authorization when allowlist is set.
    if (dest.callerId && this.profile.allowedCallerIds.length > 0) {
      if (!this.profile.allowedCallerIds.includes(dest.callerId)) {
        return {
          allowed: false,
          code: "TELECOM_CALLER_ID_FORBIDDEN",
          reason: "Requested caller ID is not authorized.",
          maxDurationSec: 0,
          isEmergency,
        };
      }
    }

    return {
      allowed: true,
      maxDurationSec: this.profile.maxDurationSec,
      isEmergency,
    };
  }

  assertAllowed(dest: TelecomDestination): PolicyEvaluationResult {
    const result = this.evaluate(dest);
    if (!result.allowed) {
      throw new TelecomError(
        result.code ?? "TELECOM_FORBIDDEN",
        result.reason ?? "Telecom call blocked by policy",
        result.code === "TELECOM_NOT_CONFIGURED" || result.code === "TELECOM_CARRIER_UNCONFIGURED"
          ? 503
          : 403,
        result.code === "TELECOM_NOT_CONFIGURED"
          ? "telecomNotConfiguredTitle"
          : "telecomDisabledState",
      );
    }
    return result;
  }
}
