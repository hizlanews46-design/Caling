// Mock telephony provider for ZERO-PAID-KEYS mode.
// Implements ITelephonyProvider without calling any paid PSTN/SIP carrier.
// Stores ephemeral call state in memory so /api/cpaas/calls and status checks
// work end-to-end before a licensed carrier (e.g. jambonz BYOC / IGW) is added.

import { randomUUID } from "node:crypto";
import type {
  CallStatusResult,
  ITelephonyProvider,
  OutboundCallRequest,
  OutboundCallResult,
} from "./types.js";

interface MockCallRecord {
  callSid: string;
  to: string;
  from: string;
  status: CallStatusResult["status"];
  createdAt: number;
  terminatedAt?: string;
}

export class MockTelephonyProvider implements ITelephonyProvider {
  readonly providerId = "VOIP" as const;
  private readonly calls = new Map<string, MockCallRecord>();
  private static readonly MAX_RECORDS = 500;

  async createOutboundCall(req: OutboundCallRequest): Promise<OutboundCallResult> {
    const callSid = `mock_${randomUUID()}`;
    if (this.calls.size >= MockTelephonyProvider.MAX_RECORDS) {
      const oldest = this.calls.keys().next().value;
      if (oldest) this.calls.delete(oldest);
    }
    this.calls.set(callSid, {
      callSid,
      to: req.to,
      from: req.from,
      status: "QUEUED",
      createdAt: Date.now(),
    });
    return {
      callSid,
      status: "QUEUED",
      gatewayType: "VOIP",
      sipCode: 200,
    };
  }

  async getCallStatus(callSid: string): Promise<CallStatusResult> {
    const row = this.calls.get(callSid);
    if (!row) {
      return { callSid, status: "FAILED", gatewayType: "VOIP" };
    }
    return {
      callSid: row.callSid,
      status: row.status,
      gatewayType: "VOIP",
      durationSec: row.terminatedAt ? 0 : Math.floor((Date.now() - row.createdAt) / 1000),
      terminatedAt: row.terminatedAt,
    };
  }

  async endCall(callSid: string): Promise<void> {
    const row = this.calls.get(callSid);
    if (!row) return;
    row.status = "CANCELED";
    row.terminatedAt = new Date().toISOString();
  }

  validateWebhook(_headers: Record<string, string | undefined>, _rawBody: string): boolean {
    return true;
  }
}

export const mockTelephonyProvider = new MockTelephonyProvider();
