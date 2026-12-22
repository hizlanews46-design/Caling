# OWASP ASVS L1/L2 Subset Checklist — Mapped to Real Endpoints

Status legend: **PASS** (verified in code/automated test), **FAIL** (open gap requiring fix or accepted risk), **NA** (not applicable to this architecture).

| ASVS Area | Control | Endpoint / File | Status | Evidence / Notes |
|---|---|---|---|---|
| V2.1 Auth | Short-lived OTP hashed with pepper + constant-time compare | `POST /api/auth/otp/request`, `POST /api/auth/otp/verify` (`otp.service.ts`) | PASS | `hashOtp` + `safeEqualHex`; `debugOtp` disabled when `NODE_ENV=production` |
| V2.2 Auth | Brute-force & replay limits on OTP & backup restore | `/api/auth/otp/*`, `/api/auth/backup/restore/*` (`auth.routes.ts`, `backup.service.ts`) | PASS | Per-IP `express-rate-limit` + per-phone attempt caps + 5-attempt challenge invalidation |
| V2.2 Auth | No account enumeration on backup restore start | `POST /api/auth/backup/restore/start` (`backup.service.ts`) | PASS | Returns synthetic `{ challengeId, nonce }` when account/backup is absent |
| V3.2 Session | Cryptographically random refresh token stored as SHA-256 hash | `token.service.ts` | PASS | `randomToken(48)` hashed with `sha256Hex`; rotated on `/api/auth/refresh` |
| V3.3 Session | Refresh token reuse revokes all active sessions | `POST /api/auth/refresh` (`token.service.ts`) | PASS | Reuse of revoked token triggers `updateMany({ revokedAt })` |
| V3.4 Session | Refresh cookie flags (`HttpOnly`, `Secure`, `SameSite`) | `token.service.ts` | PASS | `httpOnly: true`, `path: /api/auth`, `secure`/`sameSite` env-driven (set `COOKIE_SECURE=true` in prod) |
| V4.1 Access | Fail-closed auth gate on private REST endpoints | `/api/calls/*`, `/api/messages/*`, `/api/users/*` | PASS | `requireAuth` middleware enforces valid JWT + active session; verified by abuse tests |
| V4.2 Access | Object-level ownership (IDOR) on call history & SIM fallback | `GET /api/calls/history`, `GET/POST /api/calls/sim-fallback` (`calls.routes.ts`) | PASS | Strictly scoped to `authed(req).sub` |
| V4.2 Access | Object-level ownership (IDOR) on Socket.io signaling | `call:answer`, `call:ice`, `call:hangup` (`signaling.gateway.ts`) | PASS | Checks `call.calleeId` / `call.callerId` membership + call state transitions; verified by abuse tests |
| V4.2 Access | B2B API key authentication, revocation & tenant scoping | `/api/b2b/v1/*` (`b2b-auth.ts`, `b2b-key.service.ts`) | PASS | `timingSafeEqual` (env) / SHA-256 lookup + `revokedAt` check (DB); per-tenant rate limits |
| V5.1 Input | Schema validation & size limits on REST and Socket.io | `auth.routes.ts`, `user.routes.ts`, `message.routes.ts`, `signaling.gateway.ts` | PASS | Zod schemas + `express.json({ limit: "256kb" })` + `maxHttpBufferSize` + `sanitizeBody` prototype-key filter |
| V5.2 Output | Block `javascript:` / `data:` URIs on profile avatars | `PATCH /api/users/me` (`user.routes.ts`) | PASS | `safeAvatarUrl` allows `http:`/`https:` only; verified by abuse tests |
| V5.3 Query | Parameterized DB queries | `prisma.ts` / Prisma ORM | PASS | No raw SQL concatenation in runtime routes |
| V10/V12 SSRF | Outbound webhook & TURN fetch SSRF defense | `webhook.dispatcher.ts`, `turn.service.ts` | PASS | Blocks loopback, RFC1918, metadata, IPv6 private/mapped ranges; Metered hostname strictly allowlisted |
| V13.2 CORS | Explicit origin allowlist (no wildcard w/ credentials) | `backend/src/app.ts` | PASS | Rejects unknown origins (`cb(null, false)`); verified by abuse tests |
| V14.2 Deps | Zero high/critical production dependency advisories | `package-lock.json` | FAIL (Accepted / Tracked) | `npm audit --omit=dev` currently reports 5 high (`prisma`, `@prisma/config`, `deepmerge-ts`, `effect`, `zod` v3->v4 major); upgrading requires coordinated Prisma/Zod major bump testing. CI gate configured in `.github/workflows/security.yml`. |
| V14.4 Headers | CSP, HSTS, `X-Content-Type-Options`, `Referrer-Policy`, `Permissions-Policy` | `backend/src/app.ts`, `vercel.json`, `netlify.toml` | PASS | Set in Helmet (prod HSTS 1 yr) and static edge configs |
| V14.4 CSP | Strict CSP without `'unsafe-inline'` | `frontend/*.html` | FAIL (Accepted Risk) | Current static pages use inline `<style>`/`<script>`; tracked as follow-up refactor to external hashed scripts/styles |
| V14.5 Errors | Generic 500 error body without stack traces | `error-handler.ts` | PASS | Returns `{ ok: false, error: { code: "INTERNAL", message: "Internal server error" } }` |
| V1.11 CPaaS | Optional telecom/CPaaS surface disabled by default | `ENABLE_CPAAS_LAYER`, `ENABLE_TELECOM_FRAMEWORK` | PASS | Both default to `false` |
| Payment | Payment card processing / PCI-DSS | N/A | NA | No payment processing in codebase |
