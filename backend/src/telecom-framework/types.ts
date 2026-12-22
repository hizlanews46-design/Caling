// Slice 10 — Modular Telecom Framework core types & extension points.
// Zero vendor/carrier dependencies. E2EE keys never enter this boundary.

export type TelecomMode =
  | "disabled"
  | "local-lab"
  | "private-pbx"
  | "carrier-sandbox"
  | "carrier-production";

export type TelecomTransport = "udp" | "tcp" | "tls";
export type TelecomAuthMethod = "none" | "digest" | "mtls" | "ip-auth" | "ephemeral-token";
export type TelecomMediaPolicy = "rtp" | "srtp-optional" | "srtp-required";

export type TelecomCallState =
  | "idle"
  | "authorizing"
  | "dialing"
  | "ringing"
  | "answered"
  | "held"
  | "rejected"
  | "busy"
  | "unavailable"
  | "failed"
  | "ended"
  | "canceled"
  | "timeout";

export type TelecomCallDirection = "outbound" | "inbound";

export interface TelecomCapabilities {
  pstnOutbound: boolean;
  inboundDid: boolean;
  privateExtensions: boolean;
  sipTls: boolean;
  srtp: boolean;
  dtmf: boolean;
  holdResume: boolean;
  transfer: boolean;
  earlyMedia: boolean;
  sessionTimers: boolean;
  failoverRoute: boolean;
  emergencyRouting: boolean;
}

export interface TelecomDestination {
  /** Extension (e.g. "1002"), SIP URI ("sip:1002@lab.internal"), or E.164 ("+8801..."). */
  target: string;
  /** Optional caller ID presentation (verified against policy). */
  callerId?: string;
  /** Internal call direction tag. */
  direction?: TelecomCallDirection;
  /** Marks whether this originated from an E2EE app-to-app call (must NEVER silently reroute to PSTN). */
  originatedAsE2eeAppCall?: boolean;
}

export interface TelecomCallHandle {
  callId: string;
  mode: TelecomMode;
  state: TelecomCallState;
  destination: string;
  callerId?: string;
  direction: TelecomCallDirection;
  startedAt: string;
  answeredAt?: string;
  endedAt?: string;
  durationSec: number;
  reason?: string;
  /** Always explicitly labeled so UI never disguises a telecom call as E2EE app-to-app. */
  label: "Telecom Call";
}

export interface TelecomCallEvent {
  callId: string;
  state: TelecomCallState;
  mode: TelecomMode;
  at: string;
  reason?: string;
  sipCode?: number;
}

export type TelecomStateListener = (event: TelecomCallEvent) => void;

export interface TelecomDialOptions {
  callId?: string;
  appUserId: string;
  deviceId: string;
  authorizationToken: string;
  maxDurationSec?: number;
  simulatedOutcome?: "answer" | "busy" | "unavailable" | "reject" | "timeout";
}

/** Unified adapter contract shared conceptually between backend and Flutter Dart. */
export interface TelecomAdapter {
  readonly mode: TelecomMode;
  isAvailable(): boolean;
  capabilities(): TelecomCapabilities;
  dial(dest: TelecomDestination, opts: TelecomDialOptions): Promise<TelecomCallHandle>;
  answer(callId: string): Promise<TelecomCallHandle>;
  reject(callId: string, reason?: string): Promise<TelecomCallHandle>;
  hangup(callId: string, reason?: string): Promise<TelecomCallHandle>;
  observeCallState(listener: TelecomStateListener): () => void;
}

/**
 * Carrier interoperability plugin contract (§10.10).
 * Carrier-specific logic MUST live inside plugins and external config — never in core.
 */
export interface CarrierPlugin {
  readonly pluginId: string;
  isConfigured(): boolean;
  registerTrunk?(): Promise<{ registered: boolean; expiresSec?: number }>;
  authenticateIpTrunk?(sourceIp: string): boolean;
  routeInboundDid?(did: string): Promise<{ sipTarget: string } | null>;
  routeOutbound?(dest: string, callerId?: string): Promise<{ trunkId: string; route: string }>;
  presentCallerId?(requested?: string): string | null;
  sendDtmf?(callId: string, digits: string): Promise<boolean>;
  negotiateCodecs?(offered: string[]): string[];
  supportsEarlyMedia(): boolean;
  hold?(callId: string): Promise<boolean>;
  resume?(callId: string): Promise<boolean>;
  transfer?(callId: string, target: string): Promise<boolean>;
  sessionTimerSec(): number;
  failoverRoute?(dest: string): string | null;
  reconcileCdr?(callId: string, externalDurationSec: number, externalCostMicros: number): Promise<void>;
}

/** Separated identity record (§10.6). Phone number is never the primary cryptographic identity. */
export interface TelecomIdentityRecord {
  appUserId: string;
  deviceIds: string[];
  revokedDeviceIds: string[];
  sipAddress: string;
  privateExtension: string;
  publicNumber?: string;
  deploymentId: string;
  updatedAt: string;
}

export interface TelecomAuditEntry {
  id: string;
  actor: string;
  action: string;
  target: string;
  detail: string;
  at: string;
}

export class TelecomError extends Error {
  constructor(
    public readonly code: string,
    message: string,
    public readonly status: number = 403,
    public readonly i18nKey: string = "telecomDisabledState",
  ) {
    super(message);
    this.name = "TelecomError";
  }
}
