# CDR Privacy Policy (Slice 10 §10.8, §10.13)

- **Data minimization:** Stored CDR envelopes contain only `callId`, `appUserId`, `mode`, `state`, `durationSec`, `createdAt`, and an AES-256-GCM encrypted payload holding direction, destination, caller ID, start/end timestamps, and cost micros.
- **No content:** Audio, video, SDP, SIP signaling bodies, SMS text, and E2EE keys are **never** stored in CDRs.
- **Redaction:** User-facing and audit views return redacted destinations (`+88****78`, `ext:1**2`, `sip:a***3@host`).
- **Immutability:** Inserts are append-only and keyed by unique `callId` to prevent replay modification.
- **Retention:** Default profile retention is `30` days (`cdrPolicy.retentionDays`), enforced via `purgeOlderThan(retentionDays)`.
- **Encryption key handling:** Set `TELECOM_CDR_ENCRYPTION_KEY` via server-side secrets. Rotating the key requires a scheduled re-encryption job for retained rows.
