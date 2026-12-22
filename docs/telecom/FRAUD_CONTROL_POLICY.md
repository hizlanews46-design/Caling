# Fraud Control Policy (Slice 10 §10.8, §10.13)

Implemented in `backend/src/telecom-framework/fraud.ts` and enforced prior to dialing:

| Control | Default (`disabled`/`local-lab`) | Behavior on Breach |
| --- | --- | --- |
| Concurrent calls / user | `2` (`4` in lab) | Rejects with `429 TELECOM_CONCURRENCY_LIMIT` + redacted alert |
| Call velocity / user | `10/min` (`20/min` in lab) | Rejects with `429 TELECOM_RATE_LIMIT` |
| Destination burst cap | `5/min` (`10/min` in lab) | Rejects with `429 TELECOM_DEST_VELOCITY` |
| Max call duration | `1800s` (`300s` in lab) | Caps duration and terminates call (`L(300000)` in Asterisk) |
| Daily spend budget | `0` (disabled for internal-only modes) | Rejects with `429 TELECOM_SPEND_CAP` when exceeded |
| Destination allowlist | Empty (fail closed) | Rejects with `403 TELECOM_DESTINATION_FORBIDDEN` (no open relay) |
| Caller-ID allowlist | Profile-configured | Rejects unauthorized CLI with `403 TELECOM_CALLER_ID_FORBIDDEN` |
| Emergency routing | `false` | Rejects emergency numbers unless explicitly enabled per deployment |
