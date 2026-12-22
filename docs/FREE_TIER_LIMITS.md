# Free-Tier Limits & Upgrade Path

- **Verified date:** `2026-12-18`
- **Mode:** `ZERO-PAID-KEYS` — every core feature runs on free tiers with mock/self-issued fallbacks where paid telecom carriers are optional add-ons.
- **Note on conflicting figures:** Several providers changed their free tiers between 2024 and 2026. Conflicting figures across official docs and secondary sources are explicitly flagged below rather than guessed.

---

## Summary Table

| Provider | Role in Stack | Free Tier Allowance | Sleep / Expiry / Hard Cap | Upgrade Path |
| --- | --- | --- | --- | --- |
| **Render** | Node.js + Socket.io signaling backend | 512 MB RAM, ~0.1 shared CPU, **750 free instance-hours/month** per workspace, **5 GB/month** outbound bandwidth (Hobby workspace; legacy docs cite 100 GB — see Conflicts) | **Spins down after 15 min idle**; ~1 min cold start; ephemeral disk wiped on spin-down; free Postgres expires after 30 days | Starter web service ($7/mo, 0.5 CPU, 512 MB RAM, always-on, zero cold start) |
| **Supabase** | Managed Postgres + Supavisor pooler | **500 MB** database, shared CPU (~500 MB RAM), **5 GB uncached + 5 GB cached egress/month** (10 GB total), **200 pooler connections**, **2 active projects**/org, **50,000 MAUs**, **1 GB** file storage | **Pauses after 7 days of inactivity** (data preserved; manual unpause required) | Pro plan (no auto-pause, larger DB & egress, daily backups) |
| **Vercel** | Static web landing / `/b2b` / `/developers` | **100 GB/month** Fast Data Transfer, **10 GB** Fast Origin Transfer, **1M CDN requests/mo**, **1M function invocations/mo**, **4 CPU-hours**, **360 GB-hours**, 1 concurrent build, 100 deploys/day, 45 min max build | **Non-commercial / personal use only** on Hobby; pauses features when quota is hit (no overage billing) | Pro plan (commercial use allowed, team collaboration, higher limits) |
| **Netlify** | Alternate static web hosting | Accounts created **on/after Sept 4, 2025**: **300 shared credits/month** (20 credits/GB bandwidth ≈ 15 GB, 15 credits/prod deploy ≈ 20 deploys, 10 credits/GB-hr compute, 2 credits/10k requests); previews/branch/failed deploys & rollbacks = 0 credits. Legacy accounts: 100 GB bandwidth + 300 build mins/mo | Hard cap — sites pause until next billing cycle when credits hit 0 | Personal / Pro plan for commercial scale and higher credit pools |
| **GitHub Actions** | CI (`ci-verify.yml`), Flutter & APK builds (`build-apk.yml`, `release-apk.yml`) | **Public repos:** unlimited standard runner minutes. **Private repos (Free):** **$12/mo compute credit** (~2,000 Linux min, 1,200 Windows min, or ~193 macOS min). **500 MB** artifact/package storage; **10 GB/repo** Actions cache; 20 concurrent jobs (5 macOS) | Workflows block when private quota/storage is hit without a payment method; 6 hr max/job | GitHub Team / Enterprise or self-hosted runners |
| **Firebase Cloud Messaging (FCM)** | Optional closed-app incoming call push | **Unlimited messages** on Spark (no-cost) plan; no credit card required | Standard platform payload size & per-second send rate limits apply | Companion services (e.g., Cloud Functions) require Blaze; **FCM itself stays free** |
| **Metered / Open Relay (TURN)** | WebRTC relay for symmetric NATs | **20 GB/month** free TURN usage on Open Relay / free tier; unlimited STUN; ports 80/443 (UDP/TCP/TURNS+TLS) + REST credentials API (note: some sources cite 500 MB trial — see Conflicts) | Generic hardcoded `openrelayproject` credentials are restricted/phased out — **free account + API key required** | Metered paid bandwidth plans or self-hosted `coturn` on a small VPS |

---

## Conflicting Figures Flagged

1. **Render Free Outbound Bandwidth (`5 GB` vs `100 GB`):**
   - Current Render Hobby workspace pricing docs cited in search results specify **5 GB/month** pooled outbound bandwidth (overage $0.15/GB on paid plans; free services may be suspended until reset).
   - Older Render docs and third-party articles still reference **100 GB/month**.
   - **Action:** Treat **5 GB/month** as the conservative planning ceiling on Render Free and verify in your Render Dashboard billing panel before launching.

2. **Metered / Open Relay Free TURN Bandwidth (`20 GB` vs `500 MB`):**
   - Primary Metered Open Relay docs state **20 GB/month** free TURN relay traffic on a registered free account.
   - Some Metered trial / third-party references cite **500 MB** for specific free/trial configurations.
   - **Action:** Verify the exact monthly allowance shown on your Metered dashboard when creating your free project, and keep `TURN_URLS` + `TURN_STATIC_AUTH_SECRET` (or `METERED_TURN_DOMAIN` + `METERED_TURN_API_KEY`) strictly in server-side env vars.

3. **Netlify Free Model (`300 credits/mo` vs `100 GB + 300 build min`):**
   - New teams created on or after **September 4, 2025** use the unified **300-credit pool** (~15 GB bandwidth *if* zero deploys/compute, or ~20 production deploys *if* zero traffic).
   - Pre-Sept 4, 2025 legacy teams may still see **100 GB bandwidth + 300 build minutes/month**.
   - **Action:** Check *Usage & billing → Billing details* in Netlify. The repo's `netlify.toml` includes an `ignore` rule to skip mobile-only deploys and conserve credits.

4. **Vercel Hobby Commercial Use:**
   - Vercel allows generous free traffic (100 GB Fast Data Transfer), but Hobby Terms of Service restrict it to **personal, non-commercial projects**. Commercial/B2B SaaS launches require Vercel Pro (or hosting static assets on a commercial-friendly free CDN/static host).

5. **GitHub Actions Private Repo Allowance (`2,000 Linux min` vs `$12 credit`):**
   - GitHub now prices Actions in compute credit ($12/month on Free private repos, which equals ~2,000 Linux min at $0.006/min). Keeping the repo public gives unlimited standard runner minutes.

---

## Operational Rules for Zero-Paid-Keys Mode

- **No keep-alive pingers.** Do not run cron jobs, UptimeRobot, or client polling loops to defeat Render's 15-minute idle sleep. Instead, the mobile client detects disconnect/cold-start delays, shows a localized **"Server waking up..."** banner, queues outbound messages, and retries `call:offer` after reconnection.
- **Keep media peer-to-peer.** Audio/video never traverses the 512 MB signaling box. Public STUN (`stun:stun.l.google.com:19302`) is enabled by default; free TURN credentials are fetched on demand through the authenticated `GET /api/calls/ice-servers` endpoint.
- **CPaaS stays behind mock drivers by default.** `ENABLE_CPAAS_LAYER=false` by default, and `SMS_PROVIDER=mock` / `VOICE_PROVIDER=mock` allow full local testing of self-issued API keys, rate limits, usage counters, and HMAC-signed webhooks without paid PSTN/SMS carrier credentials. Real SMS/PSTN carriers are optional paid add-ons.
- **Database migrations run outside boot.** Use Supabase `DIRECT_URL` (port 5432) for `prisma migrate deploy` in CI or Render's `preDeployCommand`, and `DATABASE_URL` (transaction pooler, port 6543, `?pgbouncer=true&connection_limit=1`) at runtime.

---

## Sources Cited

- Render Free Tier & Bandwidth: <https://render.com/docs/free>, <https://render.com/docs/outbound-bandwidth>
- Supabase Pricing, Billing Egress & Pausing: <https://supabase.com/pricing>, <https://supabase.com/docs/guides/platform/billing-on-supabase>, <https://supabase.com/docs/guides/platform/free-tier>
- Vercel Hobby Plan Limits & Functions: <https://vercel.com/docs/plans/hobby>, <https://vercel.com/docs/limits/overview>, <https://vercel.com/docs/functions/limitations>
- Netlify Pricing & Credit Model (post-Sept 2025): <https://www.netlify.com/pricing/>, <https://docs.netlify.com/accounts-and-billing/overview/>
- GitHub Actions Billing & Runner Limits: <https://docs.github.com/en/billing/managing-billing-for-your-products/about-billing-for-github-actions>, <https://docs.github.com/en/actions/learn-github-actions/usage-limits-billing-and-administration>
- Firebase Pricing (Spark Plan — FCM): <https://firebase.google.com/pricing>
- Metered Open Relay & TURN Credentials API: <https://www.metered.ca/tools/openrelay/>, <https://www.metered.ca/docs/turn-rest-api/get-credential/>
