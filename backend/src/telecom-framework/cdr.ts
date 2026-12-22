// CallDetailRecordService (§10.8, §10.11).
// Stores minimized, AES-256-GCM encrypted-at-rest CDR rows with append-only
// callId deduplication (replays rejected), redacted summaries, zero audio/E2EE
// content, and retention cleanup.

import { createCipheriv, createDecipheriv, createHash, hkdfSync, randomBytes } from "node:crypto";
import { redactDestination } from "./redaction.js";
import type { TelecomCallDirection, TelecomCallState, TelecomMode } from "./types.js";

export interface MinimizedCdrInput {
  callId: string;
  appUserId: string;
  mode: TelecomMode;
  direction: TelecomCallDirection;
  destination: string;
  callerId?: string;
  state: TelecomCallState;
  durationSec: number;
  startedAt: string;
  endedAt: string;
  costMicros?: number;
}

export interface StoredCdrEnvelope {
  callId: string;
  appUserId: string;
  mode: TelecomMode;
  state: TelecomCallState;
  durationSec: number;
  createdAt: string;
  /** AES-256-GCM encrypted payload (v2:salt:iv:tag:ciphertext). Never stores plaintext phone numbers. */
  encryptedPayload: string;
  reconciledCostMicros?: number;
}

export interface RedactedCdrSummary {
  callId: string;
  mode: TelecomMode;
  direction: TelecomCallDirection;
  destinationRedacted: string;
  callerIdRedacted: string;
  state: TelecomCallState;
  durationSec: number;
  startedAt: string;
  endedAt: string;
  costMicros: number;
}

export class CallDetailRecordService {
  private readonly masterKey: Buffer;
  private readonly legacyKey: Buffer;
  private readonly rows = new Map<string, StoredCdrEnvelope>();

  constructor(encryptionSecret?: string) {
    const raw =
      encryptionSecret && encryptionSecret.length >= 16
        ? encryptionSecret
        : randomBytes(32).toString("hex");
    this.masterKey = Buffer.from(raw, "utf8");
    this.legacyKey = createHash("sha256").update(raw).digest();
  }

  /** Append-only insert. Returns false when callId already exists (replay/duplicate dropped). */
  record(input: MinimizedCdrInput): boolean {
    if (this.rows.has(input.callId)) {
      return false;
    }
    const sensitivePayload = JSON.stringify({
      direction: input.direction,
      destination: input.destination,
      callerId: input.callerId ?? "",
      startedAt: input.startedAt,
      endedAt: input.endedAt,
      costMicros: input.costMicros ?? 0,
    });
    const envelope: StoredCdrEnvelope = {
      callId: input.callId,
      appUserId: input.appUserId,
      mode: input.mode,
      state: input.state,
      durationSec: Math.max(0, Math.round(input.durationSec)),
      createdAt: input.endedAt,
      encryptedPayload: this.encrypt(sensitivePayload),
    };
    this.rows.set(input.callId, envelope);
    return true;
  }

  /** Returns stored envelope (ciphertext only) for audit/encryption verification tests. */
  getEnvelope(callId: string): StoredCdrEnvelope | null {
    return this.rows.get(callId) ?? null;
  }

  /** Returns minimized, redacted summaries for the owning user only. */
  listRedactedForUser(appUserId: string, limit = 50): RedactedCdrSummary[] {
    const out: RedactedCdrSummary[] = [];
    for (const env of this.rows.values()) {
      if (env.appUserId !== appUserId) continue;
      const decoded = JSON.parse(this.decrypt(env.encryptedPayload)) as {
        direction: TelecomCallDirection;
        destination: string;
        callerId: string;
        startedAt: string;
        endedAt: string;
        costMicros: number;
      };
      out.push({
        callId: env.callId,
        mode: env.mode,
        direction: decoded.direction,
        destinationRedacted: redactDestination(decoded.destination),
        callerIdRedacted: redactDestination(decoded.callerId),
        state: env.state,
        durationSec: env.durationSec,
        startedAt: decoded.startedAt,
        endedAt: decoded.endedAt,
        costMicros: env.reconciledCostMicros ?? decoded.costMicros,
      });
    }
    return out.slice(-Math.min(Math.max(limit, 1), 200)).reverse();
  }

  reconcile(callId: string, externalCostMicros: number): boolean {
    const row = this.rows.get(callId);
    if (!row) return false;
    row.reconciledCostMicros = Math.max(0, Math.round(externalCostMicros));
    return true;
  }

  purgeOlderThan(retentionDays: number, nowMs = Date.now()): number {
    const cutoff = nowMs - retentionDays * 86_400_000;
    let removed = 0;
    for (const [id, row] of this.rows.entries()) {
      if (new Date(row.createdAt).getTime() < cutoff) {
        this.rows.delete(id);
        removed += 1;
      }
    }
    return removed;
  }

  private deriveRecordKey(salt: Buffer): Buffer {
    return Buffer.from(
      hkdfSync("sha256", this.masterKey, salt, Buffer.from("dsaialap-cdr-aes256gcm-v2"), 32),
    );
  }

  private encrypt(plaintext: string): string {
    const salt = randomBytes(16);
    const iv = randomBytes(12);
    const key = this.deriveRecordKey(salt);
    const cipher = createCipheriv("aes-256-gcm", key, iv, { authTagLength: 16 });
    const encrypted = Buffer.concat([cipher.update(plaintext, "utf8"), cipher.final()]);
    const tag = cipher.getAuthTag();
    return `v2:${salt.toString("base64")}:${iv.toString("base64")}:${tag.toString("base64")}:${encrypted.toString("base64")}`;
  }

  private decrypt(packed: string): string {
    if (typeof packed !== "string" || packed.length === 0 || packed.length > 32_768) {
      throw new Error("Invalid CDR envelope format");
    }
    const parts = packed.split(":");
    let key: Buffer;
    let ivB64: string;
    let tagB64: string;
    let dataB64: string;

    if (parts.length === 5 && parts[0] === "v2") {
      const salt = Buffer.from(parts[1], "base64");
      if (salt.length !== 16) {
        throw new Error("Invalid CDR salt length");
      }
      key = this.deriveRecordKey(salt);
      ivB64 = parts[2];
      tagB64 = parts[3];
      dataB64 = parts[4];
    } else if (parts.length === 3) {
      key = this.legacyKey;
      ivB64 = parts[0];
      tagB64 = parts[1];
      dataB64 = parts[2];
    } else {
      throw new Error("Invalid CDR envelope structure");
    }

    if (!ivB64 || !tagB64 || !dataB64) {
      throw new Error("Missing CDR envelope segment");
    }
    const iv = Buffer.from(ivB64, "base64");
    const tag = Buffer.from(tagB64, "base64");
    const ciphertext = Buffer.from(dataB64, "base64");
    if (iv.length !== 12) {
      throw new Error("Invalid CDR IV length");
    }
    if (tag.length !== 16) {
      throw new Error("Invalid CDR auth tag length");
    }
    if (ciphertext.length === 0) {
      throw new Error("Empty CDR ciphertext");
    }

    const decipher = createDecipheriv("aes-256-gcm", key, iv, { authTagLength: 16 });
    decipher.setAuthTag(tag);
    const dec = Buffer.concat([decipher.update(ciphertext), decipher.final()]);
    return dec.toString("utf8");
  }
}
