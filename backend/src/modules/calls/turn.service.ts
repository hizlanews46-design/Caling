import { createHmac } from "node:crypto";
import { env } from "../../config/env.js";

export interface IceServerEntry {
  urls: string | string[];
  username?: string;
  credential?: string;
}

export interface IceConfig {
  iceServers: IceServerEntry[];
  ttlSeconds: number;
  turnConfigured: boolean;
}

export function buildIceConfig(
  userId: string,
  options: {
    stunUrls?: string[];
    turnUrls?: string[];
    turnSecret?: string;
    ttlSeconds?: number;
    nowSeconds?: number;
  } = {},
): IceConfig {
  const stunUrls = options.stunUrls ?? env.STUN_URLS;
  const turnUrls = options.turnUrls ?? env.TURN_URLS;
  const turnSecret = options.turnSecret ?? env.TURN_STATIC_AUTH_SECRET;
  const ttlSeconds = options.ttlSeconds ?? env.TURN_TTL_SECONDS;
  const nowSeconds = options.nowSeconds ?? Math.floor(Date.now() / 1000);

  const iceServers: IceServerEntry[] = [];
  if (stunUrls.length > 0) {
    iceServers.push({ urls: stunUrls });
  }

  const turnConfigured = turnUrls.length > 0 && turnSecret.length > 0;
  if (turnConfigured) {
    const expiresAt = nowSeconds + ttlSeconds;
    const username = `${expiresAt}:${userId}`;
    const credential = createHmac("sha1", turnSecret).update(username).digest("base64");
    iceServers.push({
      urls: turnUrls,
      username,
      credential,
    });
  }

  return {
    iceServers,
    ttlSeconds,
    turnConfigured,
  };
}

/**
 * Resolve ICE servers asynchronously. Prefers local coturn HMAC credentials when
 * TURN_URLS + TURN_STATIC_AUTH_SECRET are set; otherwise optionally queries the
 * Metered TURN REST API (free tier) when METERED_TURN_DOMAIN + METERED_TURN_API_KEY
 * are configured. Falls back to public STUN on any error so calls never stall.
 */
export async function resolveIceConfig(userId: string): Promise<IceConfig> {
  const base = buildIceConfig(userId);
  if (base.turnConfigured) {
    return base;
  }
  const domain = env.METERED_TURN_DOMAIN.trim();
  const apiKey = env.METERED_TURN_API_KEY.trim();
  if (!domain || !apiKey) {
    return base;
  }
  // Strictly allow valid Metered hostnames to prevent SSRF via env misconfiguration.
  if (!/^[a-z0-9-]+(?:\.[a-z0-9-]+)*\.metered\.live$/i.test(domain)) {
    return base;
  }
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 3000);
  timer.unref?.();
  try {
    const url = new URL(`https://${domain}/api/v1/turn/credentials`);
    url.searchParams.set("apiKey", apiKey);
    const res = await fetch(url, { signal: controller.signal });
    if (!res.ok) return base;
    const payload: unknown = await res.json();
    if (!Array.isArray(payload) || payload.length === 0) return base;
    const entries: IceServerEntry[] = [];
    for (const item of payload) {
      if (!item || typeof item !== "object") continue;
      const rec = item as Record<string, unknown>;
      if (typeof rec.urls !== "string" && !Array.isArray(rec.urls)) continue;
      entries.push({
        urls: rec.urls as string | string[],
        ...(typeof rec.username === "string" ? { username: rec.username } : {}),
        ...(typeof rec.credential === "string" ? { credential: rec.credential } : {}),
      });
    }
    if (entries.length === 0) return base;
    return {
      iceServers: entries,
      ttlSeconds: env.TURN_TTL_SECONDS,
      turnConfigured: entries.some((e) =>
        Array.isArray(e.urls)
          ? e.urls.some((u) => u.startsWith("turn"))
          : e.urls.startsWith("turn"),
      ),
    };
  } catch {
    return base;
  } finally {
    clearTimeout(timer);
  }
}
