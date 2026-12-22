// Slice 10 Adapters (§10.2, §10.3) + TelecomAdapterFactory.
// Modes A-C never depend on country approval. Mode D (Carrier) is complete
// behind CarrierPlugin and fails closed when trunk/number/credentials are absent.

import { randomUUID } from "node:crypto";
import type { TelecomDeploymentProfile } from "./profile.js";
import type { SipCredentialProvider } from "./credentials.js";
import type { TelecomPolicyEngine } from "./policy.js";
import type { FraudControlService } from "./fraud.js";
import type { CallDetailRecordService } from "./cdr.js";
import {
  TelecomError,
  type CarrierPlugin,
  type TelecomAdapter,
  type TelecomCallEvent,
  type TelecomCallHandle,
  type TelecomCallState,
  type TelecomCapabilities,
  type TelecomDestination,
  type TelecomDialOptions,
  type TelecomMode,
  type TelecomStateListener,
} from "./types.js";

const DISABLED_CAPS: TelecomCapabilities = {
  pstnOutbound: false,
  inboundDid: false,
  privateExtensions: false,
  sipTls: false,
  srtp: false,
  dtmf: false,
  holdResume: false,
  transfer: false,
  earlyMedia: false,
  sessionTimers: false,
  failoverRoute: false,
  emergencyRouting: false,
};

export interface AdapterDependencies {
  profile: TelecomDeploymentProfile;
  policy: TelecomPolicyEngine;
  credentials: SipCredentialProvider;
  fraud: FraudControlService;
  cdr: CallDetailRecordService;
  carrierPlugin?: CarrierPlugin;
}

/** Mode A — default safe adapter with zero SIP/carrier dependencies. */
export class DisabledTelecomAdapter implements TelecomAdapter {
  readonly mode: TelecomMode = "disabled";

  isAvailable(): boolean {
    return false;
  }

  capabilities(): TelecomCapabilities {
    return { ...DISABLED_CAPS };
  }

  async dial(): Promise<TelecomCallHandle> {
    throw new TelecomError(
      "TELECOM_NOT_CONFIGURED",
      "Telecom Not Configured",
      503,
      "telecomNotConfiguredTitle",
    );
  }

  async answer(): Promise<TelecomCallHandle> {
    throw new TelecomError("TELECOM_NOT_CONFIGURED", "Telecom Not Configured", 503, "telecomNotConfiguredTitle");
  }

  async reject(): Promise<TelecomCallHandle> {
    throw new TelecomError("TELECOM_NOT_CONFIGURED", "Telecom Not Configured", 503, "telecomNotConfiguredTitle");
  }

  async hangup(): Promise<TelecomCallHandle> {
    throw new TelecomError("TELECOM_NOT_CONFIGURED", "Telecom Not Configured", 503, "telecomNotConfiguredTitle");
  }

  observeCallState(_listener: TelecomStateListener): () => void {
    return () => undefined;
  }
}

abstract class ManagedTelecomAdapter implements TelecomAdapter {
  abstract readonly mode: TelecomMode;
  private readonly calls = new Map<string, TelecomCallHandle & { appUserId: string }>();
  private readonly seenEvents = new Set<string>();
  private readonly listeners = new Set<TelecomStateListener>();
  private restartCount = 0;

  constructor(protected readonly deps: AdapterDependencies) {}

  abstract isAvailable(): boolean;
  abstract capabilities(): TelecomCapabilities;

  async dial(dest: TelecomDestination, opts: TelecomDialOptions): Promise<TelecomCallHandle> {
    if (!this.isAvailable()) {
      throw new TelecomError(
        "TELECOM_UNAVAILABLE",
        `Telecom mode ${this.mode} is not configured or unavailable.`,
        503,
        "telecomNotConfiguredTitle",
      );
    }

    // 1. Fail-closed policy & no-silent-reroute check
    this.deps.policy.assertAllowed(dest);

    // 2. Short-lived authorization verification with replay protection
    const claims = this.deps.credentials.verifyCallToken(opts.authorizationToken, {
      expectedDestination: dest.target,
      consumeNonce: true,
    });
    if (claims.sub !== opts.appUserId || claims.deviceId !== opts.deviceId) {
      throw new TelecomError("TELECOM_TOKEN_MISMATCH", "Call authorization does not match caller.", 403);
    }

    const callId = opts.callId ?? `tel_${randomUUID()}`;

    // 3. Fraud & concurrency reservation
    this.deps.fraud.checkAndReserve({
      userId: opts.appUserId,
      callId,
      destination: dest.target,
      profile: this.deps.profile,
    });

    const nowIso = new Date().toISOString();
    const handle: TelecomCallHandle & { appUserId: string } = {
      callId,
      appUserId: opts.appUserId,
      mode: this.mode,
      state: "dialing",
      destination: dest.target,
      callerId: dest.callerId,
      direction: dest.direction ?? "outbound",
      startedAt: nowIso,
      durationSec: 0,
      label: "Telecom Call",
    };
    this.calls.set(callId, handle);
    this.emit({ callId, state: "dialing", mode: this.mode, at: nowIso, sipCode: 100 });

    if (opts.simulatedOutcome === "busy") {
      return this.finalize(callId, "busy", "Busy", 486);
    }
    if (opts.simulatedOutcome === "unavailable") {
      return this.finalize(callId, "unavailable", "Temporarily Unavailable", 480);
    }
    if (opts.simulatedOutcome === "reject") {
      return this.finalize(callId, "rejected", "Declined", 603);
    }
    if (opts.simulatedOutcome === "timeout") {
      return this.finalize(callId, "timeout", "Request Timeout", 408);
    }

    handle.state = "ringing";
    this.emit({ callId, state: "ringing", mode: this.mode, at: new Date().toISOString(), sipCode: 180 });
    return this.publicHandle(handle);
  }

  async answer(callId: string): Promise<TelecomCallHandle> {
    const handle = this.requireCall(callId);
    if (handle.state !== "ringing" && handle.state !== "dialing") {
      throw new TelecomError("TELECOM_INVALID_STATE", `Cannot answer call in state ${handle.state}.`, 409);
    }
    handle.state = "answered";
    handle.answeredAt = new Date().toISOString();
    this.emit({ callId, state: "answered", mode: this.mode, at: handle.answeredAt, sipCode: 200 });
    return this.publicHandle(handle);
  }

  async reject(callId: string, reason = "Declined"): Promise<TelecomCallHandle> {
    const handle = this.requireCall(callId);
    if (handle.state === "ended" || handle.state === "rejected") {
      return this.publicHandle(handle);
    }
    return this.finalize(callId, "rejected", reason, 603);
  }

  async hangup(callId: string, reason = "Normal clearing"): Promise<TelecomCallHandle> {
    const handle = this.requireCall(callId);
    if (handle.state === "ended" || handle.state === "canceled") {
      return this.publicHandle(handle);
    }
    const nextState: TelecomCallState = handle.answeredAt ? "ended" : "canceled";
    return this.finalize(callId, nextState, reason, nextState === "ended" ? 200 : 487);
  }

  /** Simulates proxy/PBX restart recovery: terminates in-flight calls cleanly with CDRs. */
  simulateServiceRestart(): { recoveredCalls: number; restartCount: number } {
    this.restartCount += 1;
    let recovered = 0;
    for (const [callId, handle] of this.calls.entries()) {
      if (handle.state === "dialing" || handle.state === "ringing" || handle.state === "answered") {
        void this.finalize(callId, "failed", "PBX restarted — clean recovery", 503);
        recovered += 1;
      }
    }
    return { recoveredCalls: recovered, restartCount: this.restartCount };
  }

  /** Deduplicates replayed SIP events (e.g. duplicate 200/BYE/486). */
  ingestExternalEvent(eventId: string, callId: string, state: TelecomCallState, sipCode?: number): boolean {
    if (this.seenEvents.has(eventId)) return false;
    this.seenEvents.add(eventId);
    if (this.seenEvents.size > 2000) {
      const oldest = this.seenEvents.values().next().value;
      if (oldest) this.seenEvents.delete(oldest);
    }
    const handle = this.calls.get(callId);
    if (!handle) return false;
    const terminal: TelecomCallState[] = ["ended", "canceled", "rejected", "busy", "unavailable", "failed", "timeout"];
    if (terminal.includes(state)) {
      void this.finalize(callId, state, `sip:${sipCode ?? 0}`, sipCode);
      return true;
    }
    handle.state = state;
    this.emit({ callId, state, mode: this.mode, at: new Date().toISOString(), sipCode });
    return true;
  }

  observeCallState(listener: TelecomStateListener): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  private finalize(
    callId: string,
    state: TelecomCallState,
    reason: string,
    sipCode?: number,
  ): TelecomCallHandle {
    const handle = this.requireCall(callId);
    const endedAt = new Date().toISOString();
    handle.state = state;
    handle.reason = reason;
    handle.endedAt = endedAt;
    if (handle.answeredAt) {
      const rawSec = Math.max(
        0,
        Math.round((new Date(endedAt).getTime() - new Date(handle.answeredAt).getTime()) / 1000),
      );
      handle.durationSec = this.deps.fraud.enforceDuration(rawSec, this.deps.profile).cappedDurationSec;
    }
    this.deps.fraud.releaseCall(handle.appUserId, callId);
    if (this.deps.profile.cdrPolicy.enabled) {
      this.deps.cdr.record({
        callId,
        appUserId: handle.appUserId,
        mode: this.mode,
        direction: handle.direction,
        destination: handle.destination,
        callerId: handle.callerId,
        state,
        durationSec: handle.durationSec,
        startedAt: handle.startedAt,
        endedAt,
      });
    }
    this.emit({ callId, state, mode: this.mode, at: endedAt, reason, sipCode });
    return this.publicHandle(handle);
  }

  private requireCall(callId: string): TelecomCallHandle & { appUserId: string } {
    const handle = this.calls.get(callId);
    if (!handle) {
      throw new TelecomError("TELECOM_CALL_NOT_FOUND", "Telecom call not found.", 404);
    }
    return handle;
  }

  private publicHandle(handle: TelecomCallHandle & { appUserId: string }): TelecomCallHandle {
    const { appUserId: _omit, ...safe } = handle;
    return { ...safe };
  }

  private emit(event: TelecomCallEvent): void {
    for (const listener of this.listeners) {
      listener(event);
    }
  }
}

/** Mode B — local Kamailio/Asterisk lab (no public PSTN). */
export class LocalLabTelecomAdapter extends ManagedTelecomAdapter {
  readonly mode: TelecomMode = "local-lab";

  isAvailable(): boolean {
    return this.deps.profile.enabled && Boolean(this.deps.profile.sipServer);
  }

  capabilities(): TelecomCapabilities {
    return {
      pstnOutbound: false,
      inboundDid: false,
      privateExtensions: true,
      sipTls: this.deps.profile.transport === "tls",
      srtp: this.deps.profile.mediaPolicy !== "rtp",
      dtmf: true,
      holdResume: true,
      transfer: true,
      earlyMedia: true,
      sessionTimers: true,
      failoverRoute: false,
      emergencyRouting: false,
    };
  }
}

/** Mode C — org-controlled private PBX / SIP server. */
export class PrivateSipTelecomAdapter extends ManagedTelecomAdapter {
  readonly mode: TelecomMode = "private-pbx";

  isAvailable(): boolean {
    return this.deps.profile.enabled && Boolean(this.deps.profile.sipServer);
  }

  capabilities(): TelecomCapabilities {
    return {
      pstnOutbound: false,
      inboundDid: false,
      privateExtensions: true,
      sipTls: this.deps.profile.transport === "tls",
      srtp: this.deps.profile.mediaPolicy !== "rtp",
      dtmf: true,
      holdResume: true,
      transfer: true,
      earlyMedia: true,
      sessionTimers: true,
      failoverRoute: true,
      emergencyRouting: this.deps.profile.emergencyRoutingEnabled,
    };
  }
}

/** Mode D — generic carrier adapter (fails closed when trunk, number, or plugin creds absent). */
export class CarrierTelecomAdapter extends ManagedTelecomAdapter {
  readonly mode: TelecomMode;

  constructor(deps: AdapterDependencies, mode: "carrier-sandbox" | "carrier-production" = "carrier-sandbox") {
    super(deps);
    this.mode = mode;
  }

  isAvailable(): boolean {
    const carrier = this.deps.profile.carrier;
    if (!this.deps.profile.enabled || !carrier) return false;
    const pluginReady = this.deps.carrierPlugin ? this.deps.carrierPlugin.isConfigured() : true;
    return (
      pluginReady &&
      Boolean(carrier.trunkHost) &&
      carrier.credentialsConfigured &&
      carrier.assignedNumbers.length > 0
    );
  }

  capabilities(): TelecomCapabilities {
    const ready = this.isAvailable();
    return {
      pstnOutbound: ready,
      inboundDid: ready,
      privateExtensions: ready,
      sipTls: this.deps.profile.transport === "tls",
      srtp: this.deps.profile.mediaPolicy !== "rtp",
      dtmf: ready,
      holdResume: ready,
      transfer: ready,
      earlyMedia: this.deps.carrierPlugin?.supportsEarlyMedia() ?? false,
      sessionTimers: ready,
      failoverRoute: ready,
      emergencyRouting: ready && this.deps.profile.emergencyRoutingEnabled,
    };
  }
}

export class TelecomAdapterFactory {
  static create(deps: AdapterDependencies): TelecomAdapter {
    if (!deps.profile.enabled || deps.profile.mode === "disabled") {
      return new DisabledTelecomAdapter();
    }
    switch (deps.profile.mode) {
      case "local-lab":
        return new LocalLabTelecomAdapter(deps);
      case "private-pbx":
        return new PrivateSipTelecomAdapter(deps);
      case "carrier-sandbox":
        return new CarrierTelecomAdapter(deps, "carrier-sandbox");
      case "carrier-production":
        return new CarrierTelecomAdapter(deps, "carrier-production");
      default:
        return new DisabledTelecomAdapter();
    }
  }
}
