# Concurrency, Signaling Scaling & Media Architecture

## 1. Media Off the Backend
Audio and video media **never** traverse the Node.js signaling server (`backend/`).
- **1:1 calls:** Peer-to-peer WebRTC with STUN (`STUN_URLS`) and short-lived HMAC-SHA1 TURN credentials issued via `GET /api/calls/ice-servers` (`turn.service.ts`).
- **TURN capacity guidance:**
  - Roughly 10–20% of mobile calls behind symmetric NATs or carrier-grade NAT require TURN relay.
  - Voice (Opus ~32–48 kbps bidirectional) consumes ~0.6–0.9 MB/min per relayed call; SD/720p video consumes ~7–18 MB/min per relayed call.
  - On the Metered free tier (flagged as 20 GB/mo vs 500 MB trial in `docs/FREE_TIER_LIMITS.md`), always verify actual quota before launch and plan a dedicated `coturn` VM (not co-located with signaling) once relayed traffic exceeds 20 GB/mo.
  - Always expose `turn:` on UDP/3478 and `turns:` on TCP/443 for restrictive firewalls.

## 2. Group-Call Topology Decision
Implemented in `backend/src/modules/calls/group-call.adapter.ts`:
- **`<= 4` participants:** Full P2P **mesh** (`provider: "p2p-mesh"`). Zero server media cost and minimal latency.
- **`> 4` participants:** Route to an external **SFU** (`provider: "livekit"` or `"mediasoup"`) behind feature flags:
  - `ENABLE_SFU_GROUP_CALLS=false` (default off)
  - `SFU_PROVIDER=none` (`livekit` | `mediasoup`)
  - `SFU_MAX_MESH_PARTICIPANTS=4`
  - Optional LiveKit credentials: `LIVEKIT_URL`, `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET` (server-side only).

## 3. Horizontal Socket.io Scaling & Transport Policy
Implemented in `backend/src/modules/signaling/redis-bridge.ts`:
- **Transport:** Mobile client (`mobile/lib/services/signaling_service.dart`) forces **WebSocket-only** transport (`setTransports(['websocket'])`), eliminating Engine.IO polling sticky-session drift behind load balancers.
- **Sticky sessions:** If HTTP long-polling is ever re-enabled for restrictive proxies, configure load-balancer session affinity (cookie or IP hash) on `/socket.io/`.
- **Cross-instance relay:** Set `ENABLE_REDIS_ADAPTER=true` with a shared TLS Redis (`REDIS_URL=rediss://...`). Single-instance deploys (`render.yaml` Starter) keep `ENABLE_REDIS_ADAPTER=false` for zero pub/sub overhead.
- **Per-user caps & heartbeat tuning (`backend/src/config/env.ts`):**
  - `SIGNALING_MAX_SOCKETS_PER_USER=5` (blocks connection-exhaustion abuse per account)
  - `SIGNALING_EVENT_RATE_LIMIT_PER_SEC=30` (per-socket token window)
  - `SIGNALING_MAX_BUFFER_SIZE=1048576` (1 MB Engine.IO packet cap)
  - `SIGNALING_PING_INTERVAL_MS=25000`, `pingTimeout=20000`, `perMessageDeflate=false`, `allowEIO3=false`
- **Node memory ceiling:** `NODE_OPTIONS=--max-old-space-size=384` on 512 MB Render Starter instances.

## 4. Client Resilience
- `mobile/lib/services/signaling_service.dart`: jittered exponential backoff (`reconnectionDelay: 1000`, `reconnectionDelayMax: 15000`, `randomizationFactor: 0.5`, `reconnectionAttempts: 12`), bounded offline message queue (100 msgs), `"wakingUp"` / reconnecting banner state.
- `mobile/lib/services/webrtc_call_service.dart`: ICE restart backoff (1s/2s/4s), periodic WebRTC stats polling (4s), adaptive video bitrate (`1.2 Mbps` good, `350 kbps` fair), and automatic **audio-first fallback** (disables outbound video track on poor RTT).
