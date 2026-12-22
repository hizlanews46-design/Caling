import path from "node:path";
import express from "express";
import type { Request, Response } from "express";
import cors from "cors";
import helmet from "helmet";
import cookieParser from "cookie-parser";
import rateLimit from "express-rate-limit";
import { env } from "./config/env.js";
import { getPrismaMode } from "./lib/prisma.js";
import { getRedisMode } from "./lib/redis.js";
import { authRouter } from "./modules/auth/auth.routes.js";
import { userRouter } from "./modules/users/user.routes.js";
import { messageRouter } from "./modules/messages/message.routes.js";
import { callsRouter } from "./modules/calls/calls.routes.js";
import { b2bRouter } from "./modules/b2b/b2b.routes.js";
import { errorHandler } from "./middleware/error-handler.js";
import { requestIdMiddleware } from "./middleware/request-id.js";
import { sanitizeBody } from "./middlewares/sanitize.js";
import { cloudflareSecurityHeaders } from "./middlewares/security-headers.js";
import { TIER_RPM } from "./services/b2b/b2b-key.service.js";
import { WEBHOOK_TIMEOUT_MS } from "./services/b2b/webhook.dispatcher.js";
import { WEBHOOK_RETRY_POLICY } from "./services/b2b/webhook.queue.js";

const FRONTEND_DIR = path.resolve(__dirname, "../../frontend");

export async function createApp() {
  const app = express();
  app.set("trust proxy", 1);
  app.use(requestIdMiddleware);
  app.use(
    helmet({
      contentSecurityPolicy: {
        useDefaults: false,
        directives: {
          defaultSrc: ["'self'"],
          scriptSrc: ["'self'", "'unsafe-inline'"],
          styleSrc: ["'self'", "'unsafe-inline'", "https://fonts.googleapis.com"],
          fontSrc: ["'self'", "https://fonts.gstatic.com", "data:"],
          imgSrc: ["'self'", "data:", "https:"],
          connectSrc:
            env.NODE_ENV === "production"
              ? ["'self'", "https:", "wss:"]
              : ["'self'", "https:", "wss:", "http://127.0.0.1:*", "ws://127.0.0.1:*", "http://localhost:*", "ws://localhost:*"],
          objectSrc: ["'none'"],
          baseUri: ["'self'"],
          formAction: ["'self'"],
        },
      },
      frameguard: false,
      crossOriginResourcePolicy: { policy: "cross-origin" },
      hsts: env.NODE_ENV === "production" ? { maxAge: 31536000, includeSubDomains: true } : false,
    }),
  );
  app.use(cloudflareSecurityHeaders);
  const origins = [...env.CORS_ORIGINS, ...env.MASKED_ORIGINS];
  app.use(
    cors({
      origin: (origin, cb) => {
        if (!origin || origins.includes(origin)) {
          cb(null, true);
          return;
        }
        cb(null, false);
      },
      credentials: true,
      allowedHeaders: [
        "Content-Type",
        "Authorization",
        "x-dsaialap-key",
        "CF-Connecting-IP",
        "X-Request-Id",
      ],
      exposedHeaders: [
        "X-RateLimit-Limit",
        "X-RateLimit-Remaining",
        "X-RateLimit-Reset",
        "X-Request-Id",
      ],
    }),
  );
  app.use(express.json({ limit: "256kb", verify: captureRawBody }));
  app.use(express.urlencoded({ extended: false }));
  app.use(cookieParser());
  app.use(sanitizeBody);
  app.use(
    rateLimit({
      windowMs: 60_000,
      limit: 120,
      standardHeaders: true,
      legacyHeaders: false,
      skip: (req) =>
        req.path.startsWith("/api/b2b") ||
        req.path.startsWith("/api/cpaas/webhook") ||
        req.path === "/health",
    }),
  );

  app.get("/health", (_req, res) => {
    const mem = process.memoryUsage();
    const toMb = (bytes: number) => Math.round((bytes / (1024 * 1024)) * 100) / 100;
    res.json({
      ok: true,
      service: "nexus-api",
      ts: new Date().toISOString(),
      uptimeSec: Math.round(process.uptime()),
      rssMb: toMb(mem.rss),
      heapUsedMb: toMb(mem.heapUsed),
      db: getPrismaMode(),
      redis: getRedisMode(),
      cpaasEnabled: env.ENABLE_CPAAS_LAYER,
      telecomEnabled: env.ENABLE_TELECOM_FRAMEWORK,
    });
  });

  /** Public, secret-free configuration consumed by /developers so tiers/limits stay in sync with code. */
  app.get("/api/meta/limits", (_req, res) => {
    const turnMode =
      env.TURN_URLS.length > 0 && env.TURN_STATIC_AUTH_SECRET.length > 0
        ? "coturn"
        : env.METERED_TURN_DOMAIN.length > 0 && env.METERED_TURN_API_KEY.length > 0
          ? "metered"
          : "stun-only";
    res.json({
      ok: true,
      data: {
        tiers: TIER_RPM,
        cpaasKeyMaxRpm: env.CPAAS_API_KEY_MAX_RPM,
        globalRateLimitRpm: 120,
        callsRateLimitRpm: 60,
        iceRateLimitRpm: 20,
        webhook: {
          timeoutMs: WEBHOOK_TIMEOUT_MS,
          ...WEBHOOK_RETRY_POLICY,
          signatureHeader: "X-Dsaialap-Signature",
          timestampHeader: "X-Dsaialap-Timestamp",
        },
        providers: {
          sms: env.SMS_PROVIDER,
          voice: env.VOICE_PROVIDER,
          turn: turnMode,
          cpaasEnabled: env.ENABLE_CPAAS_LAYER,
          telecomEnabled: env.ENABLE_TELECOM_FRAMEWORK,
          telecomMode: env.TELECOM_PROFILE_MODE,
        },
        signalingMaxBufferBytes: env.SIGNALING_MAX_BUFFER_SIZE,
      },
    });
  });

  app.use("/api/auth", authRouter);
  app.use("/api/users", userRouter);
  app.use("/api/messages", messageRouter);
  app.use("/api/calls", callsRouter);
  app.use("/api/b2b", b2bRouter);

  // §3.2: the CPaaS/telecom layer is mounted only when explicitly enabled.
  // Every telecom import happens lazily through this branch so the default
  // deployment (no ENABLE_CPAAS_LAYER) has zero startup cost from the layer.
  if (env.ENABLE_CPAAS_LAYER) {
    const { cpaasRouter } = await import("./modules/cpaas/cpaas.routes.js");
    app.use("/api/cpaas", cpaasRouter);
  }

  // Slice 10: modular telecom framework is isolated and off by default.
  if (env.ENABLE_TELECOM_FRAMEWORK) {
    const { telecomRouter } = await import("./telecom-framework/telecom.routes.js");
    app.use("/api/telecom", telecomRouter);
  }

  app.get("/.well-known/security.txt", (_req, res) => {
    res.type("text/plain; charset=utf-8");
    res.sendFile(path.join(FRONTEND_DIR, ".well-known", "security.txt"));
  });
  app.get("/llms.txt", (_req, res) => {
    res.type("text/plain; charset=utf-8");
    res.sendFile(path.join(FRONTEND_DIR, "llms.txt"));
  });
  app.get("/b2b", (_req, res) => {
    res.sendFile(path.join(FRONTEND_DIR, "b2b.html"));
  });
  app.get("/developers", (_req, res) => {
    res.sendFile(path.join(FRONTEND_DIR, "developers.html"));
  });
  app.use(express.static(FRONTEND_DIR));
  app.get("*", (req, res, next) => {
    if (req.path.startsWith("/api/") || req.path === "/health") {
      next();
      return;
    }
    res.status(404).sendFile(path.join(FRONTEND_DIR, "404.html"));
  });

  app.use(errorHandler);
  return app;
}

/** Keep the raw request bytes for provider webhook signature verification. */
function captureRawBody(req: Request, _res: Response, buf: Buffer): void {
  (req as Request & { rawBody?: string }).rawBody = buf.toString("utf8");
}
