import { EventEmitter } from "node:events";
import Redis from "ioredis";
import { env } from "../config/env.js";
import { logger } from "./logger.js";

const useMockRedis =
  !env.REDIS_URL ||
  env.REDIS_URL.startsWith("mock://") ||
  env.REDIS_URL.startsWith("memory://");

type KvEntry = { value: string; expiresAt?: number };

export interface RedisLike {
  get(key: string): Promise<string | null>;
  set(key: string, value: string, mode?: string, duration?: number): Promise<"OK">;
  del(...keys: string[]): Promise<number>;
  incr(key: string): Promise<number>;
  expire(key: string, seconds: number): Promise<number>;
  ttl(key: string): Promise<number>;
  keys(pattern: string): Promise<string[]>;
  rpush(key: string, ...values: string[]): Promise<number>;
  lpop(key: string): Promise<string | null>;
  ltrim(key: string, start: number, stop: number): Promise<"OK">;
  lrange(key: string, start: number, stop: number): Promise<string[]>;
  publish(channel: string, message: string): Promise<number>;
  subscribe(channel: string): Promise<number>;
  unsubscribe(channel?: string): Promise<number>;
  on(event: string, listener: (...args: any[]) => void): any;
  quit(): Promise<"OK">;
}

const mockBus = new EventEmitter();
mockBus.setMaxListeners(50);

function createMockRedis(): RedisLike {
  const kv = new Map<string, KvEntry>();
  const lists = new Map<string, string[]>();
  const emitter = new EventEmitter();
  const subscribed = new Set<string>();
  const listeners = new Map<string, (msg: string) => void>();

  const isExpired = (entry: KvEntry | undefined): boolean => {
    if (!entry) return true;
    return entry.expiresAt !== undefined && Date.now() >= entry.expiresAt;
  };

  const getEntry = (key: string): KvEntry | undefined => {
    const entry = kv.get(key);
    if (isExpired(entry)) {
      if (entry) kv.delete(key);
      return undefined;
    }
    return entry;
  };

  return {
    async get(key: string) {
      return getEntry(key)?.value ?? null;
    },
    async set(key: string, value: string, mode?: string, duration?: number) {
      const expiresAt =
        mode?.toUpperCase() === "EX" && typeof duration === "number"
          ? Date.now() + duration * 1000
          : mode?.toUpperCase() === "PX" && typeof duration === "number"
            ? Date.now() + duration
            : undefined;
      kv.set(key, { value, expiresAt });
      return "OK";
    },
    async del(...keys: string[]) {
      let deleted = 0;
      for (const k of keys) {
        if (kv.delete(k)) deleted += 1;
        if (lists.delete(k)) deleted += 1;
      }
      return deleted;
    },
    async incr(key: string) {
      const existing = getEntry(key);
      const next = (existing ? Number.parseInt(existing.value, 10) || 0 : 0) + 1;
      kv.set(key, { value: String(next), expiresAt: existing?.expiresAt });
      return next;
    },
    async expire(key: string, seconds: number) {
      const entry = getEntry(key);
      if (!entry) return 0;
      entry.expiresAt = Date.now() + seconds * 1000;
      return 1;
    },
    async ttl(key: string) {
      const entry = getEntry(key);
      if (!entry) return -2;
      if (entry.expiresAt === undefined) return -1;
      return Math.max(0, Math.ceil((entry.expiresAt - Date.now()) / 1000));
    },
    async keys(pattern: string) {
      const escaped = pattern
        .replace(/[.+^${}()|[\]\\]/g, "\\$&")
        .replace(/\*/g, ".*")
        .replace(/\?/g, ".");
      const re = new RegExp(`^${escaped}$`);
      const out: string[] = [];
      for (const k of kv.keys()) {
        if (getEntry(k) && re.test(k)) out.push(k);
      }
      for (const k of lists.keys()) {
        if (re.test(k) && !out.includes(k)) out.push(k);
      }
      return out;
    },
    async rpush(key: string, ...values: string[]) {
      const list = lists.get(key) ?? [];
      list.push(...values);
      lists.set(key, list);
      return list.length;
    },
    async lpop(key: string) {
      const list = lists.get(key);
      if (!list || list.length === 0) return null;
      return list.shift() ?? null;
    },
    async ltrim(key: string, start: number, stop: number) {
      const list = lists.get(key);
      if (!list) return "OK";
      const len = list.length;
      const normStart = start < 0 ? Math.max(0, len + start) : start;
      const normStop = stop < 0 ? len + stop : Math.min(len - 1, stop);
      if (normStart > normStop || normStart >= len) {
        lists.set(key, []);
      } else {
        lists.set(key, list.slice(normStart, normStop + 1));
      }
      return "OK";
    },
    async lrange(key: string, start: number, stop: number) {
      const list = lists.get(key);
      if (!list) return [];
      const len = list.length;
      const normStart = start < 0 ? Math.max(0, len + start) : start;
      const normStop = stop < 0 ? len + stop : Math.min(len - 1, stop);
      if (normStart > normStop || normStart >= len) return [];
      return list.slice(normStart, normStop + 1);
    },
    async publish(channel: string, message: string) {
      const count = mockBus.listenerCount(channel);
      mockBus.emit(channel, message);
      return count;
    },
    async subscribe(channel: string) {
      if (!subscribed.has(channel)) {
        subscribed.add(channel);
        const handler = (message: string) => {
          emitter.emit("message", channel, message);
        };
        listeners.set(channel, handler);
        mockBus.on(channel, handler);
      }
      return subscribed.size;
    },
    async unsubscribe(channel?: string) {
      if (channel) {
        const handler = listeners.get(channel);
        if (handler) {
          mockBus.off(channel, handler);
          listeners.delete(channel);
        }
        subscribed.delete(channel);
      } else {
        for (const [ch, handler] of listeners.entries()) {
          mockBus.off(ch, handler);
        }
        listeners.clear();
        subscribed.clear();
      }
      return subscribed.size;
    },
    on(event: string, listener: (...args: any[]) => void) {
      emitter.on(event, listener);
      return emitter;
    },
    async quit() {
      for (const [ch, handler] of listeners.entries()) {
        mockBus.off(ch, handler);
      }
      listeners.clear();
      subscribed.clear();
      return "OK";
    },
  };
}

let realRedis: Redis | null = null;
let mockActive = useMockRedis;
let activeRedis: RedisLike = createMockRedis();

function activateMock(reason: string): void {
  if (mockActive) return;
  mockActive = true;
  if (realRedis) {
    realRedis.disconnect();
    realRedis = null;
  }
  activeRedis = createMockRedis();
  logger.warn({ reason }, "redis unavailable — using in-memory Redis mock");
}

export async function connectRedis(): Promise<void> {
  if (useMockRedis) {
    logger.warn("REDIS_URL not configured — using in-memory Redis mock");
    return;
  }
  const client = new Redis(env.REDIS_URL, {
    maxRetriesPerRequest: 1,
    enableReadyCheck: true,
    lazyConnect: true,
    connectTimeout: 1500,
    retryStrategy: () => null,
  });
  client.on("error", () => {
    // Handled by connect() fallback below; avoid unhandled error spam.
  });
  try {
    await client.connect();
    await client.ping();
    realRedis = client;
    mockActive = false;
    activeRedis = client as unknown as RedisLike;
    logger.info("redis connected");
  } catch (err) {
    client.disconnect();
    activateMock(err instanceof Error ? err.message : "connection failed");
  }
}

export const redis: RedisLike = new Proxy({} as RedisLike, {
  get(_target, prop: keyof RedisLike) {
    const value = (activeRedis as Record<keyof RedisLike, any>)[prop];
    return typeof value === "function" ? value.bind(activeRedis) : value;
  },
});

export function createRedisSubscriber(): RedisLike {
  if (mockActive || useMockRedis) {
    return createMockRedis();
  }
  const sub = new Redis(env.REDIS_URL, {
    maxRetriesPerRequest: 1,
    enableReadyCheck: true,
    connectTimeout: 1500,
    retryStrategy: () => null,
  });
  sub.on("error", () => undefined);
  return sub as unknown as RedisLike;
}

export function getRedisMode(): "real" | "fallback" {
  return mockActive || useMockRedis ? "fallback" : "real";
}

export async function disconnectRedis(): Promise<void> {
  if (realRedis) {
    await realRedis.quit().catch(() => undefined);
    realRedis = null;
  } else {
    await activeRedis.quit();
  }
}
