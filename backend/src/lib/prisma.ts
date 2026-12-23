import { randomUUID } from "node:crypto";
import { PrismaClient } from "@prisma/client";
import { env } from "../config/env.js";
import { logger } from "./logger.js";

const useMockDb =
  !env.DATABASE_URL ||
  env.DATABASE_URL.startsWith("mock://") ||
  env.DATABASE_URL.startsWith("memory://");

type Row = Record<string, any>;

function matchesWhere(row: Row, where?: Row): boolean {
  if (!where) return true;
  for (const [key, cond] of Object.entries(where)) {
    if (cond === undefined) continue;
    if (key === "OR" && Array.isArray(cond)) {
      if (!cond.some((sub) => matchesWhere(row, sub))) return false;
      continue;
    }
    if (key === "AND" && Array.isArray(cond)) {
      if (!cond.every((sub) => matchesWhere(row, sub))) return false;
      continue;
    }
    if (key === "blockerId_blockedId" && cond && typeof cond === "object") {
      if (row.blockerId !== cond.blockerId || row.blockedId !== cond.blockedId) return false;
      continue;
    }
    if (key === "userId_keyId" && cond && typeof cond === "object") {
      if (row.userId !== cond.userId || row.keyId !== cond.keyId) return false;
      continue;
    }
    const val = row[key];
    if (cond === null) {
      if (val !== null && val !== undefined) return false;
      continue;
    }
    if (cond instanceof Date) {
      if (!(val instanceof Date) || val.getTime() !== cond.getTime()) return false;
      continue;
    }
    if (typeof cond === "object") {
      if ("in" in cond && Array.isArray(cond.in)) {
        if (!cond.in.includes(val)) return false;
      }
      if ("lt" in cond && cond.lt !== undefined) {
        const cmp = cond.lt instanceof Date ? cond.lt.getTime() : cond.lt;
        const cur = val instanceof Date ? val.getTime() : val;
        if (!(cur < cmp)) return false;
      }
      if ("gte" in cond && cond.gte !== undefined) {
        const cmp = cond.gte instanceof Date ? cond.gte.getTime() : cond.gte;
        const cur = val instanceof Date ? val.getTime() : val;
        if (!(cur >= cmp)) return false;
      }
      if ("lte" in cond && cond.lte !== undefined) {
        const cmp = cond.lte instanceof Date ? cond.lte.getTime() : cond.lte;
        const cur = val instanceof Date ? val.getTime() : val;
        if (!(cur <= cmp)) return false;
      }
      continue;
    }
    if (val !== cond) return false;
  }
  return true;
}

function applySelect(row: Row, select?: Row): Row {
  if (!select) return { ...row };
  const out: Row = {};
  for (const [k, v] of Object.entries(select)) {
    if (v) out[k] = row[k];
  }
  return out;
}

function applyOrderBy(rows: Row[], orderBy?: Row): Row[] {
  if (!orderBy) return rows;
  const entries = Object.entries(orderBy);
  if (entries.length === 0) return rows;
  const [field, dir] = entries[0];
  const factor = dir === "desc" ? -1 : 1;
  return [...rows].sort((a, b) => {
    const av = a[field] instanceof Date ? a[field].getTime() : a[field];
    const bv = b[field] instanceof Date ? b[field].getTime() : b[field];
    if (av < bv) return -1 * factor;
    if (av > bv) return 1 * factor;
    return 0;
  });
}

function createMockPrismaClient(): PrismaClient {
  const store = {
    user: [] as Row[],
    session: [] as Row[],
    message: [] as Row[],
    oneTimePreKey: [] as Row[],
    blockedContact: [] as Row[],
    call: [] as Row[],
    simFallbackLog: [] as Row[],
    apiKey: [] as Row[],
    cdr: [] as Row[],
  };

  const attachRelations = (table: keyof typeof store, row: Row, include?: Row): Row => {
    const out: Row = { ...row };
    if (!include) return out;
    if (table === "session" && include.user) {
      out.user = store.user.find((u) => u.id === row.userId) ?? null;
    }
    if (table === "blockedContact" && include.blocked) {
      const target = store.user.find((u) => u.id === row.blockedId) ?? null;
      out.blocked =
        target && typeof include.blocked === "object" && include.blocked.select
          ? applySelect(target, include.blocked.select)
          : target;
    }
    if (table === "call") {
      if (include.caller) {
        const caller = store.user.find((u) => u.id === row.callerId) ?? null;
        out.caller =
          caller && typeof include.caller === "object" && include.caller.select
            ? applySelect(caller, include.caller.select)
            : caller;
      }
      if (include.callee) {
        const callee = store.user.find((u) => u.id === row.calleeId) ?? null;
        out.callee =
          callee && typeof include.callee === "object" && include.callee.select
            ? applySelect(callee, include.callee.select)
            : callee;
      }
    }
    if (table === "user" && include.oneTimePreKeys) {
      const cfg = include.oneTimePreKeys === true ? {} : include.oneTimePreKeys;
      let keys = store.oneTimePreKey.filter(
        (k) => k.userId === row.id && matchesWhere(k, cfg.where),
      );
      keys = applyOrderBy(keys, cfg.orderBy);
      if (typeof cfg.take === "number") keys = keys.slice(0, cfg.take);
      out.oneTimePreKeys = keys;
    }
    return out;
  };

  const makeModel = (
    table: keyof typeof store,
    defaults: (data: Row) => Row,
    uniqueKey?: (row: Row) => string,
  ) => ({
    async findUnique(args: { where: Row; select?: Row; include?: Row }) {
      const row = store[table].find((r) => matchesWhere(r, args.where));
      if (!row) return null;
      return args.select ? applySelect(row, args.select) : attachRelations(table, row, args.include);
    },
    async findFirst(args?: { where?: Row; select?: Row; include?: Row }) {
      const row = store[table].find((r) => matchesWhere(r, args?.where));
      if (!row) return null;
      return args?.select ? applySelect(row, args.select) : attachRelations(table, row, args?.include);
    },
    async findMany(args?: {
      where?: Row;
      orderBy?: Row;
      take?: number;
      skip?: number;
      select?: Row;
      include?: Row;
    }) {
      let rows = store[table].filter((r) => matchesWhere(r, args?.where));
      rows = applyOrderBy(rows, args?.orderBy);
      if (typeof args?.skip === "number") rows = rows.slice(args.skip);
      if (typeof args?.take === "number") rows = rows.slice(0, args.take);
      return rows.map((r) =>
        args?.select ? applySelect(r, args.select) : attachRelations(table, r, args?.include),
      );
    },
    async create(args: { data: Row; select?: Row }) {
      const row = defaults(args.data);
      store[table].push(row);
      return args.select ? applySelect(row, args.select) : { ...row };
    },
    async createMany(args: { data: Row[]; skipDuplicates?: boolean }) {
      let count = 0;
      for (const item of args.data) {
        const candidate = defaults(item);
        if (args.skipDuplicates && uniqueKey) {
          const key = uniqueKey(candidate);
          if (store[table].some((r) => uniqueKey(r) === key)) continue;
        }
        store[table].push(candidate);
        count += 1;
      }
      return { count };
    },
    async update(args: { where: Row; data: Row; select?: Row }) {
      const row = store[table].find((r) => matchesWhere(r, args.where));
      if (!row) throw new Error(`Record not found in ${String(table)}`);
      Object.assign(row, args.data);
      if ("updatedAt" in row) row.updatedAt = new Date();
      return args.select ? applySelect(row, args.select) : { ...row };
    },
    async updateMany(args: { where?: Row; data: Row }) {
      let count = 0;
      for (const row of store[table]) {
        if (matchesWhere(row, args.where)) {
          Object.assign(row, args.data);
          count += 1;
        }
      }
      return { count };
    },
    async upsert(args: { where: Row; create: Row; update: Row }) {
      const existing = store[table].find((r) => matchesWhere(r, args.where));
      if (existing) {
        Object.assign(existing, args.update);
        if ("updatedAt" in existing) existing.updatedAt = new Date();
        return { ...existing };
      }
      const created = defaults(args.create);
      store[table].push(created);
      return { ...created };
    },
    async deleteMany(args?: { where?: Row }) {
      const before = store[table].length;
      store[table] = store[table].filter((r) => !matchesWhere(r, args?.where));
      return { count: before - store[table].length };
    },
    async count(args?: { where?: Row }) {
      return store[table].filter((r) => matchesWhere(r, args?.where)).length;
    },
  });

  const client: Record<string, any> = {
    user: makeModel("user", (d) => ({
      id: randomUUID(),
      phoneNumber: d.phoneNumber,
      publicKey: d.publicKey,
      identityKey: d.identityKey ?? null,
      signedPreKey: d.signedPreKey ?? null,
      signedPreKeySig: d.signedPreKeySig ?? null,
      displayName: d.displayName ?? null,
      avatarUrl: d.avatarUrl ?? null,
      about: d.about ?? null,
      language: d.language ?? "en",
      fcmToken: d.fcmToken ?? null,
      backupKeyHash: d.backupKeyHash ?? null,
      backupKeySalt: d.backupKeySalt ?? null,
      backupVerifier: d.backupVerifier ?? null,
      lastSeenAt: d.lastSeenAt ?? new Date(),
      createdAt: new Date(),
      updatedAt: new Date(),
    })),
    session: makeModel("session", (d) => ({
      id: randomUUID(),
      userId: d.userId,
      refreshToken: d.refreshToken,
      deviceId: d.deviceId,
      ip: d.ip,
      userAgent: d.userAgent ?? null,
      expiresAt: d.expiresAt,
      revokedAt: null,
      createdAt: new Date(),
    })),
    message: makeModel("message", (d) => ({
      id: randomUUID(),
      senderId: d.senderId,
      receiverId: d.receiverId,
      ciphertext: d.ciphertext,
      nonce: d.nonce ?? null,
      header: d.header ?? null,
      status: d.status ?? "SENT",
      createdAt: new Date(),
      deliveredAt: null,
      readAt: null,
    })),
    oneTimePreKey: makeModel(
      "oneTimePreKey",
      (d) => ({
        id: randomUUID(),
        userId: d.userId,
        keyId: d.keyId,
        publicKey: d.publicKey,
        consumed: false,
        createdAt: new Date(),
      }),
      (r) => `${r.userId}:${r.keyId}`,
    ),
    blockedContact: makeModel(
      "blockedContact",
      (d) => ({
        id: randomUUID(),
        blockerId: d.blockerId,
        blockedId: d.blockedId,
        createdAt: new Date(),
      }),
      (r) => `${r.blockerId}:${r.blockedId}`,
    ),
    call: makeModel("call", (d) => ({
      id: randomUUID(),
      callerId: d.callerId,
      calleeId: d.calleeId,
      type: d.type,
      state: d.state ?? "RINGING",
      startedAt: d.startedAt ?? null,
      endedAt: d.endedAt ?? null,
      createdAt: new Date(),
    })),
    simFallbackLog: makeModel("simFallbackLog", (d) => ({
      id: randomUUID(),
      userId: d.userId,
      destination: d.destination,
      reason: d.reason,
      transportFrom: d.transportFrom ?? "VOIP",
      createdAt: new Date(),
    })),
    apiKey: makeModel("apiKey", (d) => ({
      id: randomUUID(),
      name: d.name,
      keyPrefix: d.keyPrefix,
      keyHash: d.keyHash,
      revokedAt: null,
      lastUsedAt: null,
      createdAt: new Date(),
    })),
    cdr: makeModel(
      "cdr",
      (d) => ({
        id: randomUUID(),
        callSid: d.callSid,
        clientRef: d.clientRef ?? null,
        direction: d.direction,
        fromNumber: d.fromNumber,
        toNumber: d.toNumber,
        gatewayType: d.gatewayType,
        status: d.status,
        consentFlag: d.consentFlag ?? false,
        durationSec: d.durationSec ?? 0,
        costMicros: d.costMicros ?? 0,
        meshHops: d.meshHops ?? null,
        bitrate: d.bitrate ?? null,
        jitterMs: d.jitterMs ?? null,
        packetLossPct: d.packetLossPct ?? null,
        createdAt: new Date(),
      }),
      (r) => String(r.callSid),
    ),
    async $transaction<T>(fn: (tx: typeof client) => Promise<T>): Promise<T> {
      return fn(client);
    },
    async $connect() {
      return undefined;
    },
    async $disconnect() {
      return undefined;
    },
  };

  return client as unknown as PrismaClient;
}

let prismaMode: "real" | "fallback" = useMockDb ? "fallback" : "real";

export let prisma: PrismaClient = useMockDb
  ? createMockPrismaClient()
  : new PrismaClient({
      log: env.NODE_ENV === "development" ? ["warn", "error"] : ["error"],
    });

export function getPrismaMode(): "real" | "fallback" {
  return prismaMode;
}

export async function connectPrisma(): Promise<void> {
  if (useMockDb) {
    prismaMode = "fallback";
    logger.warn("DATABASE_URL not configured — using in-memory Prisma mock");
    return;
  }
  try {
    await prisma.$connect();
    prismaMode = "real";
    logger.info("postgres connected");
  } catch (err) {
    const failed = prisma;
    prismaMode = "fallback";
    prisma = createMockPrismaClient();
    await failed.$disconnect().catch(() => undefined);
    const code = (err as { errorCode?: string } | null)?.errorCode;
    const reason = err instanceof Error ? err.message.split("\n")[0] : String(err);
    logger.warn({ code, reason }, "postgres unavailable — falling back to in-memory Prisma mock");
  }
}

export async function disconnectPrisma(): Promise<void> {
  await prisma.$disconnect();
}
