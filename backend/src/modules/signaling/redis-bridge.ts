import { randomUUID } from "node:crypto";
import type { Server } from "socket.io";
import { createRedisSubscriber, redis, type RedisLike } from "../../lib/redis.js";
import { logger } from "../../lib/logger.js";

const BRIDGE_CHANNEL = "signaling:bridge:v1";

interface BridgeEnvelope {
  origin: string;
  event: string;
  payload: unknown;
  toSocketId?: string;
  toUserId?: string;
}

export interface SignalingBridge {
  instanceId: string;
  emitToSocket(socketId: string, event: string, payload: unknown): Promise<void>;
  emitToUser(userId: string, event: string, payload: unknown): Promise<void>;
  stop(): Promise<void>;
}

/**
 * Lightweight Redis pub/sub bridge for horizontal Socket.io scaling.
 * Enabled via ENABLE_REDIS_ADAPTER=true so single-instance deploys have zero
 * extra pub/sub overhead. Delivers targeted user/socket events across nodes.
 */
export async function createSignalingBridge(
  io: Server,
  options: {
    enabled: boolean;
    instanceId?: string;
    publisher?: RedisLike;
    subscriber?: RedisLike;
  },
): Promise<SignalingBridge> {
  const instanceId = options.instanceId ?? randomUUID();

  if (!options.enabled) {
    return {
      instanceId,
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

  const pub = options.publisher ?? redis;
  const sub = options.subscriber ?? createRedisSubscriber();

  const onMessage = (channel: string, raw: string) => {
    if (channel !== BRIDGE_CHANNEL) return;
    let env: BridgeEnvelope;
    try {
      env = JSON.parse(raw) as BridgeEnvelope;
    } catch {
      return;
    }
    if (env.origin === instanceId) return;
    if (env.toSocketId) {
      io.to(env.toSocketId).emit(env.event, env.payload);
    } else if (env.toUserId) {
      io.to(`user:${env.toUserId}`).emit(env.event, env.payload);
    }
  };

  sub.on("message", onMessage);
  await sub.subscribe(BRIDGE_CHANNEL);
  logger.info({ instanceId, channel: BRIDGE_CHANNEL }, "signaling redis bridge active");

  return {
    instanceId,
    async emitToSocket(socketId, event, payload) {
      io.to(socketId).emit(event, payload);
      const envelope: BridgeEnvelope = { origin: instanceId, toSocketId: socketId, event, payload };
      await pub.publish(BRIDGE_CHANNEL, JSON.stringify(envelope)).catch(() => undefined);
    },
    async emitToUser(userId, event, payload) {
      io.to(`user:${userId}`).emit(event, payload);
      const envelope: BridgeEnvelope = { origin: instanceId, toUserId: userId, event, payload };
      await pub.publish(BRIDGE_CHANNEL, JSON.stringify(envelope)).catch(() => undefined);
    },
    async stop() {
      await sub.unsubscribe(BRIDGE_CHANNEL).catch(() => undefined);
      await sub.quit().catch(() => undefined);
    },
  };
}
