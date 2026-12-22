# Telecom Troubleshooting Guide (Slice 10 §10.13)

| Symptom | Likely Cause | Fix |
| --- | --- | --- |
| App shows **"Telecom Not Configured"** | `ENABLE_TELECOM_FRAMEWORK=false` or `TELECOM_PROFILE_MODE=disabled` | Intentional fail-closed state. Enable a valid profile or use app-to-app WebRTC / Mesh Voice. |
| `503 TELECOM_CARRIER_UNCONFIGURED` | Trunk host, assigned DID, or credentials missing | Complete external carrier config in secret store or use `local-lab` / `private-pbx`. |
| `403 TELECOM_DESTINATION_FORBIDDEN` | Target does not match `allowedDestinationPatterns` | Check profile regexes; never use `.*` in production (prevents open relay). |
| `403 TELECOM_NO_SILENT_REROUTE` | E2EE app call attempted telecom fallback | Intentional security guard; let the user explicitly choose a Telecom Call. |
| `401 TELECOM_TOKEN_REPLAY` | Authorization token reused | Request a fresh single-use token from `POST /api/telecom/authorize`. |
| `401 TELECOM_DEVICE_REVOKED` | Device was revoked via `/devices/:id/revoke` | Re-authenticate and register a new device ID. |
| Kamailio returns `403 Relaying Forbidden` | Domain not `lab.internal` or `asterisk` | Point client/SIPp to `sip:10xx@lab.internal`. |
| Asterisk fails to start | Missing `LAB_EXT_1001_PASSWORD` / `LAB_EXT_1002_PASSWORD` | Export env vars before running `docker compose`. |
| One-way audio in lab | RTP port range blocked or NAT mismatch | Verify `rtp_symmetric=yes`, `force_rport=yes`, and `rtpengine` ports `30000-30100`. |
