import type { Server, Socket } from "socket.io";
import { CallState, CallType } from "@prisma/client";
import { z } from "zod";
import { env } from "../../config/env.js";
import { prisma } from "../../lib/prisma.js";
import { logger } from "../../lib/logger.js";
import { tokenService } from "../auth/token.service.js";
import { messageService } from "../messages/message.service.js";
import { fcmService } from "../push/fcm.service.js";
import { presenceStore } from "./presence.store.js";
import type { SignalingBridge } from "./redis-bridge.js";

interface AuthedSocket extends Socket {
  userId: string;
  deviceId: string;
}

const MAX_SDP_BYTES = 128_000;
const MAX_CIPHERTEXT_BYTES = 64_000;
const MAX_CLIENT_ID_CACHE = 500;

const callOfferSchema = z.object({
  to: z.string().min(1).max(128),
  sdp: z.string().min(1).max(MAX_SDP_BYTES),
  type: z.enum(["AUDIO", "VIDEO"]).default("AUDIO"),
});

const callAnswerSchema = z.object({
  callId: z.string().min(1).max(128),
  to: z.string().min(1).max(128),
  sdp: z.string().min(1).max(MAX_SDP_BYTES),
});

const callIceSchema = z.object({
  callId: z.string().min(1).max(128),
  to: z.string().min(1).max(128),
  candidate: z
    .record(z.string().max(64), z.unknown())
    .refine(
      (obj) => Object.keys(obj).length <= 20 && JSON.stringify(obj).length <= 4_096,
      "ICE candidate exceeds size limit",
    ),
});

const callHangupSchema = z.object({
  callId: z.string().min(1).max(128),
  to: z.string().min(1).max(128),
  reason: z.string().max(64).optional(),
});

const messageSendSchema = z.object({
  to: z.string().min(1).max(128),
  ciphertext: z.string().min(1).max(MAX_CIPHERTEXT_BYTES),
  nonce: z.string().max(256).optional(),
  header: z.string().max(4096).optional(),
  clientId: z.string().max(128).optional(),
});

const messageDeliveredSchema = z.object({
  id: z.string().min(1).max(128),
  to: z.string().min(1).max(128),
});

const messageReadSchema = z.object({
  ids: z.array(z.string().min(1).max(128)).min(1).max(100),
  to: z.string().min(1).max(128),
});

const prekeySchema = z.object({
  to: z.string().min(1).max(128),
  bundle: z
    .record(z.string().max(64), z.unknown())
    .refine(
      (obj) => Object.keys(obj).length <= 32 && JSON.stringify(obj).length <= 16_384,
      "Prekey bundle exceeds size limit",
    ),
});

function createEventRateLimiter(maxPerSec: number): () => boolean {
  let windowStart = Date.now();
  let count = 0;
  return () => {
    const now = Date.now();
    if (now - windowStart >= 1_000) {
      windowStart = now;
      count = 0;
    }
    count += 1;
    return count <= maxPerSec;
  };
}

function defaultBridge(io: Server): SignalingBridge {
  return {
    instanceId: "local",
    async emitToSocket(socketId, event, payload) {
      io.to(socketId).emit(event, payload);
    },
    async emitToUser(userId, event, payload) {
      io.to(`user:${userId}`).emit(event, payload);
    },
    async stop() {
      return undefined;
    },
  };
}

export function attachSignaling(io: Server, bridge?: SignalingBridge): void {
  const relay = bridge ?? defaultBridge(io);
  const socketsByUser = new Map<string, Set<string>>();
  const seenClientIds = new Map<string, Map<string, string>>();

  const recordClientId = (userId: string, clientId: string, messageId: string) => {
    let map = seenClientIds.get(userId);
    if (!map) {
      map = new Map();
      seenClientIds.set(userId, map);
    }
    map.set(clientId, messageId);
    if (map.size > MAX_CLIENT_ID_CACHE) {
      const oldest = map.keys().next().value;
      if (oldest) map.delete(oldest);
    }
  };

  io.use((socket, next) => {
    try {
      const header =
        (socket.handshake.auth?.token as string | undefined) ||
        (socket.handshake.headers.authorization as string | undefined);
      const raw = header?.startsWith("Bearer ") ? header.slice(7) : header;
      if (!raw) {
        next(new Error("UNAUTHORIZED"));
        return;
      }
      const claims = tokenService.verifyAccess(raw);
      void tokenService.assertSession(claims.sid, claims.sub).then(
        () => {
          const active = socketsByUser.get(claims.sub);
          if (active && active.size >= env.SIGNALING_MAX_SOCKETS_PER_USER) {
            next(new Error("TOO_MANY_CONNECTIONS"));
            return;
          }
          (socket as AuthedSocket).userId = claims.sub;
          (socket as AuthedSocket).deviceId = claims.deviceId;
          next();
        },
        () => next(new Error("UNAUTHORIZED")),
      );
    } catch {
      next(new Error("UNAUTHORIZED"));
    }
  });

  io.on("connection", (raw) => {
    const socket = raw as AuthedSocket;
    let userSockets = socketsByUser.get(socket.userId);
    if (!userSockets) {
      userSockets = new Set();
      socketsByUser.set(socket.userId, userSockets);
    }
    userSockets.add(socket.id);
    void onConnect(socket, relay, socketsByUser, seenClientIds, recordClientId);
  });
}

async function emitToPeer(
  relay: SignalingBridge,
  peerUserId: string,
  event: string,
  payload: unknown,
): Promise<boolean> {
  const targetSocketId = await presenceStore.getSocketId(peerUserId);
  if (targetSocketId) {
    await relay.emitToSocket(targetSocketId, event, payload);
    return true;
  }
  await relay.emitToUser(peerUserId, event, payload);
  return false;
}

async function onConnect(
  socket: AuthedSocket,
  relay: SignalingBridge,
  socketsByUser: Map<string, Set<string>>,
  seenClientIds: Map<string, Map<string, string>>,
  recordClientId: (userId: string, clientId: string, messageId: string) => void,
): Promise<void> {
  const allowEvent = createEventRateLimiter(env.SIGNALING_EVENT_RATE_LIMIT_PER_SEC);

  await presenceStore.setOnline(socket.userId, socket.id);
  await prisma.user.update({
    where: { id: socket.userId },
    data: { lastSeenAt: new Date() },
  });
  socket.join(`user:${socket.userId}`);
  logger.info({ userId: socket.userId }, "socket connected");

  const guard = (ack?: (res: { ok: boolean; error?: string }) => void): boolean => {
    if (!allowEvent()) {
      ack?.({ ok: false, error: "RATE_LIMITED" });
      return false;
    }
    return true;
  };

  socket.on("presence:ping", async () => {
    if (!guard()) return;
    await presenceStore.heartbeat(socket.userId, socket.id);
  });

  socket.on("call:offer", async (rawPayload: unknown, ack?) => {
    if (!guard(ack)) return;
    const parsed = callOfferSchema.safeParse(rawPayload);
    if (!parsed.success) {
      ack?.({ ok: false, error: "INVALID_PAYLOAD" });
      return;
    }
    const payload = parsed.data;
    if (payload.to === socket.userId) {
      ack?.({ ok: false, error: "INVALID_TARGET" });
      return;
    }
    try {
      const blocked = await prisma.blockedContact.findFirst({
        where: {
          OR: [
            { blockerId: payload.to, blockedId: socket.userId },
            { blockerId: socket.userId, blockedId: payload.to },
          ],
        },
      });
      if (blocked) {
        ack?.({ ok: false, error: "BLOCKED" });
        return;
      }

      const call = await prisma.call.create({
        data: {
          callerId: socket.userId,
          calleeId: payload.to,
          type: payload.type === "VIDEO" ? CallType.VIDEO : CallType.AUDIO,
          state: CallState.RINGING,
        },
      });
      const online = await emitToPeer(relay, payload.to, "call:offer", {
        callId: call.id,
        from: socket.userId,
        sdp: payload.sdp,
        type: payload.type,
      });
      if (!online) {
        const caller = await prisma.user.findUnique({
          where: { id: socket.userId },
          select: { displayName: true, phoneNumber: true },
        });
        await fcmService.notifyIncomingCall(
          payload.to,
          caller?.displayName || caller?.phoneNumber || "Nexus",
          call.id,
          payload.type,
          socket.userId,
        );
      }
      ack?.({ ok: true, callId: call.id });
    } catch (err) {
      logger.error({ err }, "call:offer failed");
      ack?.({ ok: false });
    }
  });

  socket.on("call:answer", async (rawPayload: unknown, ack?) => {
    if (!guard(ack)) return;
    const parsed = callAnswerSchema.safeParse(rawPayload);
    if (!parsed.success) {
      ack?.({ ok: false, error: "INVALID_PAYLOAD" });
      return;
    }
    const payload = parsed.data;
    try {
      const call = await prisma.call.findUnique({ where: { id: payload.callId } });
      if (!call) {
        ack?.({ ok: false, error: "CALL_NOT_FOUND" });
        return;
      }
      // Prevent IDOR: only the callee may answer, and prevent replay on non-RINGING calls.
      if (call.calleeId !== socket.userId) {
        ack?.({ ok: false, error: "FORBIDDEN" });
        return;
      }
      if (call.state !== CallState.RINGING) {
        ack?.({ ok: false, error: "INVALID_STATE" });
        return;
      }
      await prisma.call.update({
        where: { id: payload.callId },
        data: { state: CallState.ACTIVE, startedAt: new Date() },
      });
      await emitToPeer(relay, call.callerId, "call:answer", {
        callId: payload.callId,
        from: socket.userId,
        sdp: payload.sdp,
      });
      ack?.({ ok: true });
    } catch (err) {
      logger.error({ err }, "call:answer failed");
      ack?.({ ok: false });
    }
  });

  socket.on("call:ice", async (rawPayload: unknown, ack?) => {
    if (!guard(ack)) return;
    const parsed = callIceSchema.safeParse(rawPayload);
    if (!parsed.success) {
      ack?.({ ok: false, error: "INVALID_PAYLOAD" });
      return;
    }
    const payload = parsed.data;
    try {
      const call = await prisma.call.findUnique({ where: { id: payload.callId } });
      if (!call) {
        ack?.({ ok: false, error: "CALL_NOT_FOUND" });
        return;
      }
      // Prevent IDOR: only call participants may exchange ICE candidates.
      if (call.callerId !== socket.userId && call.calleeId !== socket.userId) {
        ack?.({ ok: false, error: "FORBIDDEN" });
        return;
      }
      const peerId = call.callerId === socket.userId ? call.calleeId : call.callerId;
      await emitToPeer(relay, peerId, "call:ice", {
        callId: payload.callId,
        from: socket.userId,
        candidate: payload.candidate,
      });
      ack?.({ ok: true });
    } catch (err) {
      logger.error({ err }, "call:ice failed");
      ack?.({ ok: false });
    }
  });

  socket.on("call:hangup", async (rawPayload: unknown, ack?) => {
    if (!guard(ack)) return;
    const parsed = callHangupSchema.safeParse(rawPayload);
    if (!parsed.success) {
      ack?.({ ok: false, error: "INVALID_PAYLOAD" });
      return;
    }
    const payload = parsed.data;
    try {
      const call = await prisma.call.findUnique({ where: { id: payload.callId } });
      if (!call) {
        ack?.({ ok: false, error: "CALL_NOT_FOUND" });
        return;
      }
      // Prevent IDOR: only call participants may hang up.
      if (call.callerId !== socket.userId && call.calleeId !== socket.userId) {
        ack?.({ ok: false, error: "FORBIDDEN" });
        return;
      }
      if (
        call.state === CallState.ENDED ||
        call.state === CallState.MISSED ||
        call.state === CallState.REJECTED
      ) {
        ack?.({ ok: true, idempotent: true });
        return;
      }
      const nextState =
        call.state === CallState.RINGING
          ? payload.reason === "reject"
            ? CallState.REJECTED
            : CallState.MISSED
          : CallState.ENDED;
      await prisma.call.update({
        where: { id: payload.callId },
        data: { state: nextState, endedAt: new Date() },
      });
      if (nextState === CallState.MISSED) {
        const caller = await prisma.user.findUnique({
          where: { id: call.callerId },
          select: { displayName: true, phoneNumber: true },
        });
        await fcmService.notifyMissedCall(
          call.calleeId,
          caller?.displayName || caller?.phoneNumber || "Nexus",
          call.type,
        );
      }
      const peerId = call.callerId === socket.userId ? call.calleeId : call.callerId;
      await emitToPeer(relay, peerId, "call:hangup", {
        callId: payload.callId,
        from: socket.userId,
        reason: payload.reason,
      });
      ack?.({ ok: true });
    } catch (err) {
      logger.error({ err }, "call:hangup failed");
      ack?.({ ok: false });
    }
  });

  socket.on("message:send", async (rawPayload: unknown, ack?) => {
    if (!guard(ack)) return;
    const parsed = messageSendSchema.safeParse(rawPayload);
    if (!parsed.success) {
      ack?.({ ok: false, error: "INVALID_PAYLOAD" });
      return;
    }
    const payload = parsed.data;
    try {
      // Idempotency guard against replayed message:send with same clientId.
      if (payload.clientId) {
        const existingId = seenClientIds.get(socket.userId)?.get(payload.clientId);
        if (existingId) {
          ack?.({ ok: true, id: existingId, status: "SENT", clientId: payload.clientId, duplicate: true });
          return;
        }
      }

      const stored = await messageService.storeEncrypted({
        senderId: socket.userId,
        receiverId: payload.to,
        ciphertext: payload.ciphertext,
        nonce: payload.nonce,
        header: payload.header,
      });
      if (payload.clientId) {
        recordClientId(socket.userId, payload.clientId, stored.id);
      }
      await emitToPeer(relay, payload.to, "message:incoming", {
        id: stored.id,
        from: socket.userId,
        ciphertext: stored.ciphertext,
        nonce: stored.nonce,
        header: stored.header,
        createdAt: stored.createdAt.toISOString(),
      });
      ack?.({ ok: true, id: stored.id, status: "SENT", clientId: payload.clientId });
      socket.emit("message:receipt", { id: stored.id, status: "SENT", clientId: payload.clientId });
    } catch (err) {
      logger.error({ err }, "message:send failed");
      ack?.({ ok: false });
    }
  });

  socket.on("message:delivered", async (rawPayload: unknown, ack?) => {
    if (!guard(ack)) return;
    const parsed = messageDeliveredSchema.safeParse(rawPayload);
    if (!parsed.success) {
      ack?.({ ok: false, error: "INVALID_PAYLOAD" });
      return;
    }
    const payload = parsed.data;
    try {
      await messageService.markDelivered(payload.id, socket.userId);
      const msg = await prisma.message.findUnique({ where: { id: payload.id } });
      if (msg && msg.receiverId === socket.userId) {
        await emitToPeer(relay, msg.senderId, "message:receipt", {
          id: payload.id,
          status: "DELIVERED",
        });
      }
      ack?.({ ok: true });
    } catch {
      ack?.({ ok: false });
    }
  });

  socket.on("message:read", async (rawPayload: unknown, ack?) => {
    if (!guard(ack)) return;
    const parsed = messageReadSchema.safeParse(rawPayload);
    if (!parsed.success) {
      ack?.({ ok: false, error: "INVALID_PAYLOAD" });
      return;
    }
    const payload = parsed.data;
    try {
      await messageService.markRead(payload.ids, socket.userId);
      await emitToPeer(relay, payload.to, "message:receipt", {
        ids: payload.ids,
        status: "READ",
      });
      ack?.({ ok: true });
    } catch {
      ack?.({ ok: false });
    }
  });

  socket.on("e2ee:prekey", (rawPayload: unknown, ack?) => {
    if (!guard(ack)) return;
    const parsed = prekeySchema.safeParse(rawPayload);
    if (!parsed.success) {
      ack?.({ ok: false, error: "INVALID_PAYLOAD" });
      return;
    }
    const payload = parsed.data;
    void emitToPeer(relay, payload.to, "e2ee:prekey", {
      from: socket.userId,
      bundle: payload.bundle,
    });
    ack?.({ ok: true });
  });

  socket.on("disconnect", async () => {
    await presenceStore.setOffline(socket.id);
    const set = socketsByUser.get(socket.userId);
    if (set) {
      set.delete(socket.id);
      if (set.size === 0) {
        socketsByUser.delete(socket.userId);
        await prisma.user.update({
          where: { id: socket.userId },
          data: { lastSeenAt: new Date() },
        });
      }
    }
    logger.info({ userId: socket.userId }, "socket disconnected");
  });
}
