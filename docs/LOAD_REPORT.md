# Load & Two-Instance Signaling Report

- **Date:** `2026-12-22`
- **Command:** `LOG_LEVEL=silent TARGET_N=100 REST_REQUESTS=200 MESSAGES_PER_PAIR=3 node scripts/load-test.mjs`
- **Environment:** Node.js `v22.24.0`, Linux x64, 2 real HTTP + Socket.io v4 instances (`ENABLE_REDIS_ADAPTER=true` equivalent via `createSignalingBridge`) running in-process with in-memory Prisma/Redis fallback.
- **Important Scope Note:** Live multi-host testing against managed Supabase Postgres, TLS Redis, and Render Starter hardware is **UNVERIFIED** in this environment; re-run `scripts/load-test.mjs` or k6 against staging before high-volume campaigns.

## Measured Results (`TARGET_N=100`, 2 Instances)

| Metric | Measured Value | Target | Result |
|---|---:|---:|---|
| Concurrent WebSocket clients (`N`) | `100` (`50` per instance) | `100` | PASS |
| Socket connect errors | `0` | `0` | PASS |
| Socket connect latency (`p50` / `p95` / `p99`) | `36.91 ms` / `74.39 ms` / `76.44 ms` | — | RECORDED |
| Cross-instance E2EE message delivery (`instance 1 -> 2`) | `150 / 150` (`100%`) | `100%` | PASS |
| Cross-instance message latency (`p50` / `p95` / `p99`) | `28.34 ms` / `62.73 ms` / `62.86 ms` | `p95 < 300 ms` | PASS |
| REST burst (`200` simultaneous `/health` & `/api/meta/limits`) | `275.0 req/s`, `p50=553.50 ms`, `p95=665.42 ms`, `p99=673.48 ms`, `0` errors | — | RECORDED |
| Overall error rate | `0%` | `< 1%` | PASS |
| Process RSS (before -> after, 2 servers + load driver) | `184.36 MB` -> `215.07 MB` | `< 400 MB` | PASS |
| Peak CPU (1 core normalized, `1.11 s` burst) | `108.2%` | — | RECORDED |

## Additional Memory Smoke Test (`Jest`)
- **Command:** `npm test` (`backend/src/modules/signaling/memory.smoke.test.ts`)
- **Result:** `N=50` concurrent WebSocket connections, `rssBefore=273.1 MB`, `rssAfter=277.3 MB` (`< 400 MB` PASS).
- **Two-instance bridge unit test:** `backend/src/modules/signaling/redis-bridge.test.ts` delivered `20 / 20` (`100%`) cross-instance `message:incoming` events PASS.

## Media & Scaling Posture
- Media stays off the signaling backend (WebRTC P2P + external TURN via `GET /api/calls/ice-servers`).
- Group calls use P2P mesh for `<= 4` participants and route through the feature-flagged SFU adapter (`ENABLE_SFU_GROUP_CALLS=false`, `SFU_PROVIDER=none|livekit|mediasoup`) for `> 4`.
- Client uses WebSocket-only transport, jittered exponential backoff (`randomizationFactor: 0.5`), offline message queue (100 msgs), adaptive video bitrate, and automatic audio-first fallback on poor RTT.
