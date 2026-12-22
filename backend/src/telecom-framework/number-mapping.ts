// NumberMappingService (§10.6).
// Keeps appUserId, deviceId (1:N), sipAddress, privateExtension, and optional
// publicNumber strictly separated. Reassignments are audited; revoked devices
// lose telecom authorization immediately. E2EE keys are never stored here.

import { randomUUID } from "node:crypto";
import { redactDestination, redactPhone } from "./redaction.js";
import { TelecomError, type TelecomAuditEntry, type TelecomIdentityRecord } from "./types.js";

export class NumberMappingService {
  private readonly byUser = new Map<string, TelecomIdentityRecord>();
  private readonly byExtension = new Map<string, string>();
  private readonly byPublicNumber = new Map<string, string>();
  private readonly auditLog: TelecomAuditEntry[] = [];
  private nextExtension = 1001;

  assignIdentity(params: {
    appUserId: string;
    deviceId: string;
    deploymentId: string;
    sipDomain?: string;
    preferredExtension?: string;
    publicNumber?: string;
    actor?: string;
  }): TelecomIdentityRecord {
    const existing = this.byUser.get(params.appUserId);
    const domain = params.sipDomain ?? "lab.internal";
    const extension = params.preferredExtension ?? existing?.privateExtension ?? String(this.nextExtension++);

    const currentExtOwner = this.byExtension.get(extension);
    if (currentExtOwner && currentExtOwner !== params.appUserId) {
      throw new TelecomError(
        "TELECOM_EXTENSION_IN_USE",
        "Requested extension is already assigned.",
        409,
      );
    }

    if (params.publicNumber) {
      const currentNumOwner = this.byPublicNumber.get(params.publicNumber);
      if (currentNumOwner && currentNumOwner !== params.appUserId) {
        throw new TelecomError(
          "TELECOM_NUMBER_IN_USE",
          "Requested public number is already assigned.",
          409,
        );
      }
    }

    if (existing && existing.privateExtension !== extension) {
      this.byExtension.delete(existing.privateExtension);
      this.pushAudit(
        params.actor ?? "system",
        "extension.reassigned",
        params.appUserId,
        `${redactDestination(existing.privateExtension)} -> ${redactDestination(extension)}`,
      );
    }
    if (existing?.publicNumber && existing.publicNumber !== params.publicNumber) {
      this.byPublicNumber.delete(existing.publicNumber);
      this.pushAudit(
        params.actor ?? "system",
        "number.reassigned",
        params.appUserId,
        `${redactPhone(existing.publicNumber)} -> ${redactPhone(params.publicNumber)}`,
      );
    }

    const devices = new Set(existing?.deviceIds ?? []);
    devices.add(params.deviceId);
    const revoked = new Set(existing?.revokedDeviceIds ?? []);
    revoked.delete(params.deviceId);

    const record: TelecomIdentityRecord = {
      appUserId: params.appUserId,
      deviceIds: [...devices],
      revokedDeviceIds: [...revoked],
      sipAddress: `sip:${extension}@${domain}`,
      privateExtension: extension,
      publicNumber: params.publicNumber ?? existing?.publicNumber,
      deploymentId: params.deploymentId,
      updatedAt: new Date().toISOString(),
    };

    this.byUser.set(params.appUserId, record);
    this.byExtension.set(extension, params.appUserId);
    if (record.publicNumber) {
      this.byPublicNumber.set(record.publicNumber, params.appUserId);
    }
    if (!existing) {
      this.pushAudit(params.actor ?? "system", "identity.assigned", params.appUserId, redactDestination(extension));
    }
    return { ...record, deviceIds: [...record.deviceIds], revokedDeviceIds: [...record.revokedDeviceIds] };
  }

  getByUser(appUserId: string): TelecomIdentityRecord | null {
    const rec = this.byUser.get(appUserId);
    return rec
      ? { ...rec, deviceIds: [...rec.deviceIds], revokedDeviceIds: [...rec.revokedDeviceIds] }
      : null;
  }

  /** Constant-message lookup to avoid number enumeration leaks (§10.8). */
  resolveExtension(extension: string): { appUserId: string; sipAddress: string } | null {
    const userId = this.byExtension.get(extension.trim());
    if (!userId) return null;
    const rec = this.byUser.get(userId);
    return rec ? { appUserId: rec.appUserId, sipAddress: rec.sipAddress } : null;
  }

  resolvePublicNumber(publicNumber: string): { appUserId: string; sipAddress: string } | null {
    const userId = this.byPublicNumber.get(publicNumber.trim());
    if (!userId) return null;
    const rec = this.byUser.get(userId);
    return rec ? { appUserId: rec.appUserId, sipAddress: rec.sipAddress } : null;
  }

  revokeDevice(appUserId: string, deviceId: string, actor = "user"): boolean {
    const rec = this.byUser.get(appUserId);
    if (!rec) return false;
    rec.deviceIds = rec.deviceIds.filter((d) => d !== deviceId);
    if (!rec.revokedDeviceIds.includes(deviceId)) {
      rec.revokedDeviceIds.push(deviceId);
    }
    rec.updatedAt = new Date().toISOString();
    this.pushAudit(actor, "device.revoked", appUserId, `device:${deviceId.slice(0, 8)}`);
    return true;
  }

  isDeviceRevoked(appUserId: string, deviceId: string): boolean {
    const rec = this.byUser.get(appUserId);
    if (!rec) return false;
    return rec.revokedDeviceIds.includes(deviceId);
  }

  getAuditLog(): TelecomAuditEntry[] {
    return [...this.auditLog];
  }

  private pushAudit(actor: string, action: string, target: string, detail: string): void {
    this.auditLog.push({
      id: randomUUID(),
      actor,
      action,
      target,
      detail,
      at: new Date().toISOString(),
    });
    if (this.auditLog.length > 500) {
      this.auditLog.shift();
    }
  }
}
