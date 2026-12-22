# Threat Model — dsaialap / Nexus Comm

## 1. System Overview & Trust Boundaries
- **Public clients:** Flutter Android app (`mobile/`), static web pages (`frontend/`: `/`, `/developers`, `/b2b`). All client inputs are untrusted.
- **Signaling & REST edge:** Node.js/Express + Socket.io backend (`backend/`) behind TLS reverse proxy (Render / Cloudflare).
- **Data plane:** Supabase PostgreSQL (via Prisma ORM parameterized queries) and TLS Redis (sessions, OTP, rate limits, webhook queue, optional signaling bridge).
- **Media plane:** WebRTC P2P directly between devices or through external TURN (`GET /api/calls/ice-servers`); media never traverses the backend.
- **External webhooks:** Outbound HMAC-SHA256-signed HTTP POST requests from `webhook.dispatcher.ts` to tenant-configured URLs.

## 2. Primary Threats & Mitigations

| ID | Threat | Affected Surface | Mitigation | Residual Risk |
|---|---|---|---|---|
| T1 | Auth bypass / forged tokens | `/api/calls/*`, `/api/messages/*`, `/api/users/*`, Socket.io handshake | HS256-pinned JWT verification (`issuer`/`audience`), DB session revocation check (`assertSession`), fail-closed `401`/`UNAUTHORIZED` | Compromised `JWT_ACCESS_SECRET` requires secret rotation |
| T2 | IDOR on calls & signaling | `call:answer`, `call:ice`, `call:hangup`, `/api/calls/history`, `/api/calls/sim-fallback` | REST routes filter strictly by `authed(req).sub`; signaling verifies `call.calleeId` / `call.callerId` membership against DB | None for single-user scoped calls; re-test after group-call SFU rollout |
| T3 | Replayed socket events | `call:answer`, `call:hangup`, `message:send` | Call state machine rejects non-`RINGING` answers and duplicate terminal hangups; `message:send` deduplicates `clientId` per user (bounded cache) | Cross-instance `clientId` replay window if `ENABLE_REDIS_ADAPTER=true` without Redis-backed dedup |
| T4 | OTP brute force & account enumeration | `/api/auth/otp/*`, `/api/auth/backup/restore/*`, `/api/users/lookup/:phone` | Per-IP rate limiters, per-phone OTP request/verify caps (`OTP_MAX_ATTEMPTS`), constant-time `safeEqualHex`, generic backup restore responses + 5-attempt challenge invalidation, lookup rate limit | Distributed botnets across many IPs require WAF/edge bot controls |
| T5 | Oversized payloads / resource exhaustion | REST JSON body, Socket.io packets, per-user connections | `express.json({ limit: "256kb" })`, `maxHttpBufferSize: 1048576`, Zod byte caps (`MAX_SDP_BYTES=128000`, `MAX_CIPHERTEXT_BYTES=64000`), `SIGNALING_MAX_SOCKETS_PER_USER=5`, per-socket event rate limit (`30/s`) | Volumetric L3/L4 DDoS must be absorbed at CDN/edge |
| T6 | SSRF via B2B webhooks / TURN config | `webhook.dispatcher.ts`, `turn.service.ts` | `isSafeWebhookUrl` blocks loopback, RFC1918, link-local metadata (`169.254.169.254`), `.internal`/`.local`, IPv6 private/mapped ranges, and non-HTTPS in prod; Metered domain strictly allowlisted to `*.metered.live` | DNS rebinding TOCTOU remains a low residual risk for tenant-supplied webhook hosts |
| T7 | CORS & browser security bypass | `backend/src/app.ts`, `vercel.json`, `netlify.toml` | Explicit origin allowlist (`CORS_ORIGINS` + `MASKED_ORIGINS`), no wildcard with credentials, CSP, HSTS (prod), `X-Content-Type-Options`, `Referrer-Policy`, `Permissions-Policy` | Inline scripts in static HTML require `'unsafe-inline'` in CSP until externalized |
| T8 | XSS / unsafe URI schemes | `/api/users/me` (`avatarUrl`), `b2b.html` | `safeAvatarUrl` restricts schemes to `http:` / `https:`; `sanitizeBody` strips control chars and prototype-pollution keys; `b2b.html` writes via `textContent` | Always audit new HTML/JS sinks |
| T9 | B2B key leakage or cross-tenant abuse | `/api/b2b/v1/*` | SHA-256 hashed DB keys (`prisma.apiKey`), constant-time `timingSafeEqual` for env keys, per-tenant rate-limit quota, tenant-scoped `id`/`usage`/webhook dispatch | Env keys should rotate via Render secrets; DB keys support revocation |
| T10 | Supply-chain / vulnerable deps | `package-lock.json`, `backend/Dockerfile` | Non-root `USER nexus` container, CI workflow `.github/workflows/security.yml` running `npm audit`, Gitleaks, Semgrep, Trivy, and ZAP baseline | Current `npm audit --omit=dev` flags 5 high advisories (`prisma` / `zod` major bump); see `ASVS_CHECKLIST.md` |

## 3. Manual Review Recommendation
An independent external penetration test (web API, signaling, and Android binary/reverse engineering) is recommended prior to handling high-risk or regulated production traffic.
