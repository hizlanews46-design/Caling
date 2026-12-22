// Optional Express router for Slice 10 Telecom Framework.
// Mounted at /api/telecom ONLY when ENABLE_TELECOM_FRAMEWORK=true (default false).
// When disabled or misconfigured, fails closed with clear codes and zero crashes.

import { Router } from "express";
import { z } from "zod";
import { env } from "../config/env.js";
import { ok } from "../lib/http.js";
import { authed, requireAuth } from "../middleware/auth.js";
import { TelecomAdapterFactory } from "./adapters.js";
import { CallDetailRecordService } from "./cdr.js";
import { SipCredentialProvider } from "./credentials.js";
import { FraudControlService } from "./fraud.js";
import { NumberMappingService } from "./number-mapping.js";
import { TelecomPolicyEngine } from "./policy.js";
import {
  createDisabledProfile,
  createLocalLabProfile,
  createPrivatePbxProfile,
  type TelecomDeploymentProfile,
} from "./profile.js";
import { TelecomError } from "./types.js";

function buildInitialProfile(): TelecomDeploymentProfile {
  switch (env.TELECOM_PROFILE_MODE) {
    case "local-lab":
      return createLocalLabProfile("local-lab");
    case "private-pbx":
      return createPrivatePbxProfile(env.TELECOM_SIP_SERVER, undefined, "private-pbx");
    case "carrier-sandbox":
    case "carrier-production":
      // Carrier modes fail closed unless external trunk/number/credential config is supplied.
      return {
        ...createDisabledProfile(env.TELECOM_PROFILE_MODE),
        mode: env.TELECOM_PROFILE_MODE,
        enabled: true,
        transport: "tls",
        mediaPolicy: "srtp-required",
        carrier: {
          pluginId: "",
          trunkHost: "",
          assignedNumbers: [],
          credentialsConfigured: false,
          sessionTimerSec: 1800,
        },
      };
    default:
      return createDisabledProfile("default");
  }
}

export function createTelecomRuntime(profile: TelecomDeploymentProfile = buildInitialProfile()) {
  const numbers = new NumberMappingService();
  const policy = new TelecomPolicyEngine(profile);
  const credentials = new SipCredentialProvider(env.TELECOM_TOKEN_SECRET || undefined, {
    isRevokedDevice: (userId, deviceId) => numbers.isDeviceRevoked(userId, deviceId),
  });
  const fraud = new FraudControlService();
  const cdr = new CallDetailRecordService(env.TELECOM_CDR_ENCRYPTION_KEY || undefined);
  const adapter = TelecomAdapterFactory.create({ profile, policy, credentials, fraud, cdr });
  return { profile, numbers, policy, credentials, fraud, cdr, adapter };
}

const runtime = createTelecomRuntime();
export const telecomRouter = Router();

telecomRouter.get("/status", (_req, res) => {
  ok(res, {
    mode: runtime.adapter.mode,
    available: runtime.adapter.isAvailable(),
    capabilities: runtime.adapter.capabilities(),
    label: runtime.adapter.isAvailable() ? "Telecom Call" : "Telecom Not Configured",
  });
});

telecomRouter.use(requireAuth);

telecomRouter.get("/identity", (req, res) => {
  const userId = authed(req).sub;
  const deviceId = String(req.header("x-device-id") || "default-device");
  const existing =
    runtime.numbers.getByUser(userId) ??
    runtime.numbers.assignIdentity({
      appUserId: userId,
      deviceId,
      deploymentId: runtime.profile.deploymentId,
    });
  ok(res, existing);
});

telecomRouter.post("/authorize", (req, res, next) => {
  try {
    const userId = authed(req).sub;
    const body = z
      .object({
        destination: z.string().min(1).max(128),
        deviceId: z.string().min(1).max(128).default("default-device"),
        callerId: z.string().max(32).optional(),
        originatedAsE2eeAppCall: z.boolean().optional(),
      })
      .parse(req.body ?? {});

    const identity =
      runtime.numbers.getByUser(userId) ??
      runtime.numbers.assignIdentity({
        appUserId: userId,
        deviceId: body.deviceId,
        deploymentId: runtime.profile.deploymentId,
      });

    runtime.policy.assertAllowed({
      target: body.destination,
      callerId: body.callerId,
      originatedAsE2eeAppCall: body.originatedAsE2eeAppCall,
    });

    const auth = runtime.credentials.issueCallToken({
      appUserId: userId,
      deviceId: body.deviceId,
      sipAddress: identity.sipAddress,
      destination: body.destination,
      mode: runtime.adapter.mode,
    });
    ok(res, {
      authorizationToken: auth.token,
      expiresAt: auth.expiresAt,
      ttlSec: auth.ttlSec,
      mode: runtime.adapter.mode,
      label: "Telecom Call",
    });
  } catch (err) {
    if (err instanceof TelecomError) {
      res.status(err.status).json({
        ok: false,
        error: { code: err.code, message: err.message, i18nKey: err.i18nKey },
      });
      return;
    }
    next(err);
  }
});

telecomRouter.post("/dial", async (req, res, next) => {
  try {
    const userId = authed(req).sub;
    const body = z
      .object({
        destination: z.string().min(1).max(128),
        deviceId: z.string().min(1).max(128).default("default-device"),
        callerId: z.string().max(32).optional(),
        authorizationToken: z.string().min(10).max(2048),
        originatedAsE2eeAppCall: z.boolean().optional(),
      })
      .parse(req.body ?? {});

    const handle = await runtime.adapter.dial(
      {
        target: body.destination,
        callerId: body.callerId,
        originatedAsE2eeAppCall: body.originatedAsE2eeAppCall,
      },
      {
        appUserId: userId,
        deviceId: body.deviceId,
        authorizationToken: body.authorizationToken,
      },
    );
    ok(res, handle, 202);
  } catch (err) {
    if (err instanceof TelecomError) {
      res.status(err.status).json({
        ok: false,
        error: { code: err.code, message: err.message, i18nKey: err.i18nKey },
      });
      return;
    }
    next(err);
  }
});

telecomRouter.post("/calls/:callId/answer", async (req, res, next) => {
  try {
    ok(res, await runtime.adapter.answer(req.params.callId));
  } catch (err) {
    if (err instanceof TelecomError) {
      res.status(err.status).json({ ok: false, error: { code: err.code, message: err.message } });
      return;
    }
    next(err);
  }
});

telecomRouter.post("/calls/:callId/reject", async (req, res, next) => {
  try {
    ok(res, await runtime.adapter.reject(req.params.callId));
  } catch (err) {
    if (err instanceof TelecomError) {
      res.status(err.status).json({ ok: false, error: { code: err.code, message: err.message } });
      return;
    }
    next(err);
  }
});

telecomRouter.post("/calls/:callId/hangup", async (req, res, next) => {
  try {
    ok(res, await runtime.adapter.hangup(req.params.callId));
  } catch (err) {
    if (err instanceof TelecomError) {
      res.status(err.status).json({ ok: false, error: { code: err.code, message: err.message } });
      return;
    }
    next(err);
  }
});

telecomRouter.get("/cdr", (req, res) => {
  const userId = authed(req).sub;
  ok(res, runtime.cdr.listRedactedForUser(userId));
});

telecomRouter.post("/devices/:deviceId/revoke", (req, res) => {
  const userId = authed(req).sub;
  const revoked = runtime.numbers.revokeDevice(userId, req.params.deviceId, userId);
  ok(res, { revoked, deviceId: req.params.deviceId });
});
