# Deployment & Rollback Runbook

Target architecture:
- **Frontend & Developer Docs**: Vercel (or Netlify) serving `frontend/` statically.
- **Signaling & REST API**: Render Web Service (`render.yaml`, Starter always-on plan, single Node.js process, `NODE_OPTIONS=--max-old-space-size=384`).
- **Database**: Supabase Postgres (`DATABASE_URL` transaction pooler port `6543` with `?pgbouncer=true&connection_limit=1`; `DIRECT_URL` direct port `5432` for Prisma Migrate).
- **Redis**: Managed TLS Redis (`rediss://...`) for OTP, presence, rate limits, and webhook retry queues.
- **TURN Relay**: External hosted TURN (or separate coturn VM) — never run coturn on the signaling host.
- **Mobile Releases**: GitHub Actions `.github/workflows/build-apk.yml` (tag-triggered signed release APK).

---

## 1. Pre-Deploy Verification

Run locally or confirm green in CI before deploying:

```bash
node scripts/verify-design-tokens.mjs
npm run lint --prefix backend
npm run typecheck --prefix backend
npm test -- --runInBand
BASE_URL=http://127.0.0.1:3000 node scripts/smoke-test.mjs
```

CI workflows to confirm green:
- `.github/workflows/build-apk.yml` (Flutter `pub get`, `gen-l10n`, `analyze`, `test`, `build apk --debug`, signed release APK)
- `.github/workflows/ci-verify.yml` (`actionlint`, `yamllint`, Postgres 16 Prisma migrate, backend lint/typecheck/build/test)
- `.github/workflows/security.yml` (`npm audit`, Gitleaks, Semgrep, Trivy, OWASP ZAP baseline on dispatch)
- `.github/workflows/web-ux-verify.yml` (Playwright `360`/`768`/`1280` light & dark, axe-core, Lighthouse CI)

---

## 2. Backend Deploy (Render + Supabase)

1. Connect the GitHub repository to Render and apply `render.yaml`.
2. In Render Dashboard &rarr; Environment, set all `sync: false` secrets:
   - `DATABASE_URL` — Supabase pooler URL (`port 6543`, `?pgbouncer=true&connection_limit=1`)
   - `DIRECT_URL` — Supabase direct URL (`port 5432`)
   - `REDIS_URL` — TLS Redis URL
   - `CORS_ORIGINS` — exact frontend origin(s), e.g. `https://<YOUR_FRONTEND_HOST>`
   - `TURN_URLS` & `TURN_STATIC_AUTH_SECRET` — from external TURN provider
   - Leave `ENABLE_CPAAS_LAYER=false` and `ENABLE_TELECOM_FRAMEWORK=false` unless licensed integrations are configured.
3. Render runs `buildCommand` (`npm ci && npm run build`), `preDeployCommand` (`npx prisma migrate deploy --schema=backend/prisma/schema.prisma`), and starts `node backend/dist/index.js`.
4. Confirm `/health` returns HTTP `200` with `"ok": true`.

---

## 3. Frontend Deploy (Vercel or Netlify)

### Vercel
1. Import repository in Vercel (Root Directory: repo root to use `/vercel.json`, or `frontend/` to use `/frontend/vercel.json`).
2. Confirm `/api/(.*)` rewrite points to your real Render/custom API domain.
3. Verify `/`, `/developers`, `/b2b`, `/favicon.svg`, `/og-image.svg`, `/robots.txt`, and `/sitemap.xml` all serve with expected `Content-Type` and security headers.

### Netlify
1. Import repository in Netlify; `netlify.toml` publishes `frontend/` automatically with trailing-slash redirects and security/cache headers.
2. Add a reverse-proxy redirect rule for `/api/*` if hosting frontend and API on separate origins.

---

## 4. Post-Deploy Live Smoke Tests

Run against the deployed URLs:

```bash
# Against frontend (static routes + SEO assets + proxied API)
BASE_URL=https://<YOUR_FRONTEND_HOST> node scripts/smoke-test.mjs

# Against backend directly (health, meta, auth gate, TURN 401, Socket.io)
BASE_URL=https://<YOUR_API_HOST> node scripts/smoke-test.mjs
```

Pass criteria:
- `/`, `/developers`, `/b2b`, `/favicon.svg`, `/og-image.svg`, `/robots.txt`, `/sitemap.xml` return `200`.
- `/health` returns `200` with `ok: true`, `cpaasEnabled: false`, `telecomEnabled: false`.
- `/api/meta/limits` returns `200` with configured rate-limit tiers.
- `/api/calls/history` and `/api/calls/ice-servers` return `401` without a Bearer token.
- `/socket.io/?EIO=4&transport=polling` returns `200` containing `"sid"`.

---

## 5. Manual Checklist (External Accounts & Secrets)

- **DNS & HTTPS**: Point `A`/`CNAME` records for frontend and API domains; enable automatic TLS and verify HSTS header.
- **Env Vars**: Set `DATABASE_URL`, `DIRECT_URL`, `REDIS_URL`, `CORS_ORIGINS`, `DSAIALAP_B2B_KEYS` (if needed), and generated JWT/backup secrets.
- **TURN Account**: Provision external TURN service (e.g., Metered / Open Relay or separate coturn host) and configure `TURN_URLS` + `TURN_STATIC_AUTH_SECRET`.
- **Android Release Keystore**: Add `KEYSTORE_BASE64`, `STORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` in GitHub repository secrets for tag-triggered release signing (`v*` via `release-apk.yml` -> `build-apk.yml`).
- **Firebase (Optional Push)**: Configure `FCM_PROJECT_ID`, `FCM_CLIENT_EMAIL`, `FCM_PRIVATE_KEY` only when enabling `ENABLE_INCOMING_CALL_PUSH=true`.
- **Monitoring & Alerts**: Configure an external uptime check on `GET /health` (expect HTTP `200`, JSON `"ok": true`) with email/Slack alerts, attach error tracking (e.g., Sentry DSN in Render secrets), and alert on 5xx rate > 1% or RSS > 400 MB.
- **Search & AI Indexing**: Verify domain ownership in Google Search Console and Bing Webmaster Tools via DNS TXT, submit `https://<YOUR_FRONTEND_HOST>/sitemap.xml`, run URL Inspection on `/`, `/developers`, and `/b2b`, and Request indexing.
- **External Security Testing**: Schedule an independent penetration test before handling high-risk or regulated traffic.

---

## 6. Rollback Plan

### Frontend (Vercel)
1. Open Vercel Dashboard &rarr; **Deployments**.
2. Select the last known-good production deployment &rarr; **Promote to Production** (instant rollback, no rebuild).
3. Re-run `BASE_URL=https://<YOUR_FRONTEND_HOST> node scripts/smoke-test.mjs`.

### Frontend (Netlify)
1. Open Netlify Dashboard &rarr; **Deploys**.
2. Select the last known-good deploy &rarr; **Publish deploy**.

### Backend (Render)
1. Open Render Dashboard &rarr; `dsaialap-api` &rarr; **Events**.
2. Select the previous healthy deploy &rarr; **Rollback to this deploy**.
3. Verify `/health` returns `ok: true` and re-run `BASE_URL=https://<YOUR_API_HOST> node scripts/smoke-test.mjs`.

### Database (Prisma + Supabase)
- **Additive migrations** (new nullable columns/tables): Safe to leave in place when rolling back app code.
- **Breaking migrations**:
  1. Restore from Supabase point-in-time recovery (PITR) or daily backup if data corruption occurred.
  2. Never run `prisma migrate reset` in production.
  3. Ship a forward corrective SQL migration tested against a staging database, applied via `DIRECT_URL`.
  4. If a migration failed mid-apply, inspect `_prisma_migrations` and resolve with `npx prisma migrate resolve --rolled-back <MIGRATION_NAME> --schema=backend/prisma/schema.prisma` using `DIRECT_URL`.
