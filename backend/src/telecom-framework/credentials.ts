// SipCredentialProvider (§10.6, §10.8).
// Issues short-lived, HMAC-signed client call authorization tokens with replay
// protection (unique jti nonce) and credential rotation. Never exposes permanent
// SIP passwords, carrier credentials, or E2EE keys to clients.

import { createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import { TelecomError, type TelecomMode } from "./types.js";

export interface CallAuthClaims {
  jti: string;
  sub: string;
  deviceId: string;
  sipAddress: string;
  destination: string;
  mode: TelecomMode;
  iat: number;
  exp: number;
  keyVersion: number;
}

export interface IssuedCallAuthorization {
  token: string;
  expiresAt: string;
  ttlSec: number;
  claims: CallAuthClaims;
}

export class SipCredentialProvider {
  private currentKeyVersion = 1;
  private readonly keys = new Map<number, string>();
  private readonly consumedNonces = new Map<string, number>();
  private readonly isRevokedDevice: (appUserId: string, deviceId: string) => boolean;

  constructor(
    initialSecret?: string,
    options?: { isRevokedDevice?: (appUserId: string, deviceId: string) => boolean },
  ) {
    this.keys.set(
      this.currentKeyVersion,
      initialSecret && initialSecret.length >= 16 ? initialSecret : randomBytes(32).toString("hex"),
    );
    this.isRevokedDevice = options?.isRevokedDevice ?? (() => false);
  }

  getActiveKeyVersion(): number {
    return this.currentKeyVersion;
  }

  /** Rotate signing secret; optionally retire previous version immediately. */
  rotateKey(nextSecret?: string, retirePrevious = false): number {
    const prevVersion = this.currentKeyVersion;
    this.currentKeyVersion += 1;
    this.keys.set(
      this.currentKeyVersion,
      nextSecret && nextSecret.length >= 16 ? nextSecret : randomBytes(32).toString("hex"),
    );
    if (retirePrevious) {
      this.keys.delete(prevVersion);
    }
    return this.currentKeyVersion;
  }

  issueCallToken(params: {
    appUserId: string;
    deviceId: string;
    sipAddress: string;
    destination: string;
    mode: TelecomMode;
    ttlSec?: number;
    nowSec?: number;
  }): IssuedCallAuthorization {
    if (this.isRevokedDevice(params.appUserId, params.deviceId)) {
      throw new TelecomError(
        "TELECOM_DEVICE_REVOKED",
        "Device has been revoked and cannot receive telecom authorization.",
        403,
      );
    }
    const ttlSec = Math.min(Math.max(params.ttlSec ?? 60, 10), 300);
    const iat = params.nowSec ?? Math.floor(Date.now() / 1000);
    const exp = iat + ttlSec;
    const claims: CallAuthClaims = {
      jti: randomBytes(16).toString("hex"),
      sub: params.appUserId,
      deviceId: params.deviceId,
      sipAddress: params.sipAddress,
      destination: params.destination,
      mode: params.mode,
      iat,
      exp,
      keyVersion: this.currentKeyVersion,
    };
    const encoded = Buffer.from(JSON.stringify(claims), "utf8").toString("base64url");
    const secret = this.keys.get(this.currentKeyVersion)!;
    const sig = createHmac("sha256", secret).update(encoded).digest("base64url");
    return {
      token: `${encoded}.${sig}`,
      expiresAt: new Date(exp * 1000).toISOString(),
      ttlSec,
      claims,
    };
  }

  verifyCallToken(
    token: string,
    opts?: { consumeNonce?: boolean; expectedDestination?: string; nowSec?: number },
  ): CallAuthClaims {
    const parts = token.split(".");
    if (parts.length !== 2) {
      throw new TelecomError("TELECOM_TOKEN_INVALID", "Malformed telecom token.", 401);
    }
    const [encoded, providedSig] = parts;
    let claims: CallAuthClaims;
    try {
      claims = JSON.parse(Buffer.from(encoded, "base64url").toString("utf8")) as CallAuthClaims;
    } catch {
      throw new TelecomError("TELECOM_TOKEN_INVALID", "Unreadable telecom token.", 401);
    }
    const secret = this.keys.get(claims.keyVersion);
    if (!secret) {
      throw new TelecomError("TELECOM_TOKEN_EXPIRED_KEY", "Signing key version retired.", 401);
    }
    const expectedSig = createHmac("sha256", secret).update(encoded).digest("base64url");
    const a = Buffer.from(providedSig);
    const b = Buffer.from(expectedSig);
    if (a.length !== b.length || !timingSafeEqual(a, b)) {
      throw new TelecomError("TELECOM_TOKEN_INVALID", "Invalid telecom token signature.", 401);
    }

    const nowSec = opts?.nowSec ?? Math.floor(Date.now() / 1000);
    if (claims.exp <= nowSec) {
      throw new TelecomError("TELECOM_TOKEN_EXPIRED", "Telecom token expired.", 401);
    }
    if (this.isRevokedDevice(claims.sub, claims.deviceId)) {
      throw new TelecomError("TELECOM_DEVICE_REVOKED", "Device telecom access revoked.", 403);
    }
    if (opts?.expectedDestination && claims.destination !== opts.expectedDestination) {
      throw new TelecomError("TELECOM_TOKEN_SCOPE", "Token not valid for this destination.", 403);
    }

    this.pruneNonces(nowSec);
    if (this.consumedNonces.has(claims.jti)) {
      throw new TelecomError("TELECOM_TOKEN_REPLAY", "Telecom token replay rejected.", 401);
    }
    if (opts?.consumeNonce !== false) {
      this.consumedNonces.set(claims.jti, claims.exp);
    }
    return claims;
  }

  private pruneNonces(nowSec: number): void {
    for (const [jti, exp] of this.consumedNonces.entries()) {
      if (exp <= nowSec) this.consumedNonces.delete(jti);
    }
  }
}
