# Telecom Framework Threat Model (Slice 10 §10.8)

## Trust Boundaries
1. **Mobile Client ↔ Core Backend (`/api/telecom/*`)**: Authenticated via Bearer JWT. Client receives only short-lived HMAC-signed call authorization tokens (10–300s TTL, single-use `jti`). Never receives SIP passwords, carrier credentials, or trunk secrets.
2. **Core Backend ↔ Separate Telecom Service (Kamailio / Asterisk / RTPengine)**: Isolated network boundary. Internal calls use mutual TLS or authenticated SIP; E2EE keys **never** cross into the SIP domain.
3. **Telecom Service ↔ External Carrier (Optional Mode D)**: Disabled unless a carrier plugin, trunk host, assigned number, and server-side credentials are configured.

## Key Threats & Mitigations
| Threat | Mitigation in Code / Config |
| --- | --- |
| Open SIP relay / toll fraud | `TelecomPolicyEngine` fails closed on empty destination allowlist; Kamailio config rejects non-lab domains (`403 Relaying Forbidden`); Asterisk dialplan rejects all non-`10xx` targets. |
| Token replay / credential theft | `SipCredentialProvider` enforces single-use `jti` nonces, expiry, signing-key rotation (`rotateKey`), and device revocation checks (`isDeviceRevoked`). |
| Unauthenticated / insecure transport | `telecomProfileSchema` forbids `authMethod=none` outside `local-lab`, requires SIP `tls` for carrier profiles, and forbids unencrypted `rtp` in `carrier-production`. |
| Silent downgrade of E2EE calls | `TelecomPolicyEngine` rejects `originatedAsE2eeAppCall: true` with `TELECOM_NO_SILENT_REROUTE`. |
| Caller-ID spoofing | `allowedCallerIds` allowlist enforced before call authorization. |
| Flood / velocity / spend abuse | `FraudControlService` enforces per-user RPM, per-destination burst cap, concurrent-call cap, max duration, and daily spend cap; Kamailio enables `pike`. |
| Number enumeration | `NumberMappingService` returns uniform null responses and audits reassignments with redacted identifiers. |
| CDR exposure & replay | `CallDetailRecordService` encrypts payloads at rest with AES-256-GCM, stores zero audio/signaling/E2EE keys, drops duplicate `callId` inserts, and returns redacted summaries. |
| Hidden recording / interception | `allowHiddenRecording: false` locked in Zod schema; dialplan contains no recording verbs. |
| Unauthorized emergency routing | `emergencyRoutingEnabled` defaults to `false`; emergency numbers are blocked unless explicitly enabled per deployment. |
| Secret leakage in logs | Pino redacts `phoneNumber`, `fromNumber`, `toNumber`, `from`, `to`, `sipPassword`, `trunkSecret`, `carrierToken`, and `telecomToken`. |
