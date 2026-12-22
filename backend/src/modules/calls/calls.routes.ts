import { Router } from "express";
import rateLimit from "express-rate-limit";
import { z } from "zod";
import { prisma } from "../../lib/prisma.js";
import { ok } from "../../lib/http.js";
import { authed, requireAuth } from "../../middleware/auth.js";
import { resolveIceConfig } from "./turn.service.js";

export const callsRouter = Router();

const callsLimiter = rateLimit({
  windowMs: 60_000,
  limit: 60,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: (req) => {
    const authUser = (req as { user?: { sub?: string } }).user?.sub;
    return authUser ? `calls:${authUser}` : req.ip || "unknown";
  },
});

const iceLimiter = rateLimit({
  windowMs: 60_000,
  limit: 20,
  standardHeaders: true,
  legacyHeaders: false,
  keyGenerator: (req) => {
    const authUser = (req as { user?: { sub?: string } }).user?.sub;
    return authUser ? `ice:${authUser}` : req.ip || "unknown";
  },
});

callsRouter.use(requireAuth);
callsRouter.use(callsLimiter);

/**
 * Authenticated WebRTC STUN/TURN configuration.
 * Media never traverses the signaling server; TURN credentials are short-lived
 * HMAC-SHA1 tokens compatible with coturn's use-auth-secret mode, or ephemeral
 * credentials fetched from Metered's free-tier REST API when configured.
 */
callsRouter.get("/ice-servers", iceLimiter, async (req, res, next) => {
  try {
    const userId = authed(req).sub;
    res.setHeader("Cache-Control", "no-store");
    ok(res, await resolveIceConfig(userId));
  } catch (err) {
    next(err);
  }
});

/** Per-user call history backed by the existing `calls` table. */
callsRouter.get("/history", async (req, res, next) => {
  try {
    const userId = authed(req).sub;
    const query = z
      .object({
        take: z.coerce.number().int().min(1).max(100).default(50),
      })
      .parse(req.query);

    const rows = await prisma.call.findMany({
      where: {
        OR: [{ callerId: userId }, { calleeId: userId }],
      },
      orderBy: { createdAt: "desc" },
      take: query.take,
      include: {
        caller: { select: { id: true, displayName: true, phoneNumber: true } },
        callee: { select: { id: true, displayName: true, phoneNumber: true } },
      },
    });
    ok(res, rows);
  } catch (err) {
    next(err);
  }
});

/** Records when the mobile client falls back to native `tel:` SIM dialing. */
callsRouter.post("/sim-fallback", async (req, res, next) => {
  try {
    const userId = authed(req).sub;
    const body = z
      .object({
        destination: z.string().trim().min(3).max(24).regex(/^[+\d*# -]+$/),
        reason: z.string().trim().min(2).max(120),
        transportFrom: z.enum(["VOIP", "MESH", "AUTO"]).default("VOIP"),
      })
      .parse(req.body);

    const created = await prisma.simFallbackLog.create({
      data: {
        userId,
        destination: body.destination,
        reason: body.reason,
        transportFrom: body.transportFrom,
      },
    });
    ok(res, created, 201);
  } catch (err) {
    next(err);
  }
});

/** Authenticated user's recent SIM fallback logs. */
callsRouter.get("/sim-fallback", async (req, res, next) => {
  try {
    const userId = authed(req).sub;
    const query = z
      .object({
        take: z.coerce.number().int().min(1).max(100).default(50),
      })
      .parse(req.query);

    const rows = await prisma.simFallbackLog.findMany({
      where: { userId },
      orderBy: { createdAt: "desc" },
      take: query.take,
    });
    ok(res, rows);
  } catch (err) {
    next(err);
  }
});
