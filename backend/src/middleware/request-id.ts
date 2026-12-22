import { randomUUID } from "node:crypto";
import type { NextFunction, Request, Response } from "express";
import { logger } from "../lib/logger.js";

const SAFE_REQ_ID = /^[A-Za-z0-9._-]{1,64}$/;

export interface RequestWithId extends Request {
  requestId?: string;
}

/**
 * Assigns a sanitized correlation ID to every request, echoes it in X-Request-Id,
 * and emits one structured completion log entry (skipping static asset noise).
 */
export function requestIdMiddleware(req: Request, res: Response, next: NextFunction): void {
  const incoming = req.get("x-request-id");
  const requestId = incoming && SAFE_REQ_ID.test(incoming) ? incoming : randomUUID();
  (req as RequestWithId).requestId = requestId;
  res.setHeader("X-Request-Id", requestId);

  const startedAt = process.hrtime.bigint();
  res.on("finish", () => {
    const durationMs = Number(process.hrtime.bigint() - startedAt) / 1_000_000;
    const isApiOrHealth = req.path.startsWith("/api/") || req.path === "/health";
    if (!isApiOrHealth) return;
    const meta = {
      requestId,
      method: req.method,
      path: req.path,
      status: res.statusCode,
      durationMs: Math.round(durationMs * 100) / 100,
    };
    if (req.path === "/health" && res.statusCode < 400) {
      logger.debug(meta, "http request");
    } else if (res.statusCode >= 500) {
      logger.error(meta, "http request");
    } else {
      logger.info(meta, "http request");
    }
  });

  next();
}
