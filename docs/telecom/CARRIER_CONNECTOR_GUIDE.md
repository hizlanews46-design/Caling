# Carrier Connector & Plugin Guide (Slice 10 §10.10, §10.12)

Carrier-specific logic **never** lives in the core app or core signaling backend. Every external carrier implements `CarrierPlugin` (`backend/src/telecom-framework/types.ts`) and is injected into `CarrierTelecomAdapter`.

## Required Extension Points
- `registerTrunk()` / `authenticateIpTrunk(sourceIp)` — SIP digest registration or IP-authenticated trunking.
- `routeInboundDid(did)` / `routeOutbound(dest, callerId)` — DID mapping and outbound route selection.
- `presentCallerId(requested)` — Verified caller-ID presentation.
- `sendDtmf(callId, digits)`, `negotiateCodecs(offered)`, `supportsEarlyMedia()`.
- `hold(callId)`, `resume(callId)`, `transfer(callId, target)`, `sessionTimerSec()`.
- `failoverRoute(dest)` — Secondary trunk failover when primary fails.
- `reconcileCdr(callId, externalDurationSec, externalCostMicros)` — Billing/CDR reconciliation.

## Activation & Fail-Closed Behavior
- Both `carrier-sandbox` and `carrier-production` fail closed (`isAvailable() === false`) unless:
  1. `carrier.trunkHost` is set,
  2. `carrier.assignedNumbers` contains at least one assigned DID/number,
  3. `carrier.credentialsConfigured === true`,
  4. `transport === "tls"` (and `mediaPolicy !== "rtp"` in `carrier-production`).
- Public PSTN/mobile activation is a **separate deployment profile** enabled only where an operator, carrier, or authorized route exists. Missing carrier resources never block development, CI, or open-source builds.
