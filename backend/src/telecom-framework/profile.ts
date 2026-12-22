// Config-driven, schema-validated TelecomDeploymentProfile (§10.9).
// Never hard-codes rules by country; the operator selects the profile per deployment.

import { z } from "zod";
import type { TelecomMode } from "./types.js";

const modeSchema = z.enum([
  "disabled",
  "local-lab",
  "private-pbx",
  "carrier-sandbox",
  "carrier-production",
]);

export const telecomProfileSchema = z
  .object({
    deploymentId: z.string().min(2).max(64).default("default"),
    mode: modeSchema.default("disabled"),
    enabled: z.boolean().default(false),
    sipServer: z.string().max(256).optional().default(""),
    transport: z.enum(["udp", "tcp", "tls"]).default("tls"),
    authMethod: z
      .enum(["none", "digest", "mtls", "ip-auth", "ephemeral-token"])
      .default("ephemeral-token"),
    mediaPolicy: z.enum(["rtp", "srtp-optional", "srtp-required"]).default("srtp-required"),
    allowedDestinationPatterns: z.array(z.string().min(1).max(128)).max(64).default([]),
    allowedCallerIds: z.array(z.string().min(1).max(32)).max(64).default([]),
    numberMappings: z
      .record(z.string().min(1).max(64), z.string().min(1).max(128))
      .refine((m) => Object.keys(m).length <= 200, "Too many number mappings")
      .default({}),
    rateLimitPerMinute: z.number().int().min(1).max(1000).default(10),
    destinationVelocityPerMinute: z.number().int().min(1).max(200).default(5),
    maxConcurrentCalls: z.number().int().min(1).max(500).default(2),
    maxDurationSec: z.number().int().min(10).max(14400).default(1800),
    maxSpendMicrosPerDay: z.number().int().min(0).max(1_000_000_000_000).default(0),
    cdrPolicy: z
      .object({
        enabled: z.boolean().default(true),
        minimize: z.boolean().default(true),
        encryptAtRest: z.boolean().default(true),
        retentionDays: z.number().int().min(1).max(3650).default(30),
      })
      .default({
        enabled: true,
        minimize: true,
        encryptAtRest: true,
        retentionDays: 30,
      }),
    emergencyRoutingEnabled: z.boolean().default(false),
    emergencyNumbers: z.array(z.string().min(2).max(10)).max(32).default([]),
    allowOpenRelay: z.literal(false).default(false),
    allowHiddenRecording: z.literal(false).default(false),
    carrier: z
      .object({
        pluginId: z.string().max(64).optional().default(""),
        trunkHost: z.string().max(256).optional().default(""),
        assignedNumbers: z.array(z.string().min(1).max(32)).max(200).default([]),
        credentialsConfigured: z.boolean().default(false),
        sessionTimerSec: z.number().int().min(90).max(3600).default(1800),
      })
      .optional(),
  })
  .superRefine((profile, ctx) => {
    if (profile.mode !== "local-lab" && profile.authMethod === "none") {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["authMethod"],
        message: "authMethod=none is forbidden outside local-lab",
      });
    }
    if (
      (profile.mode === "carrier-sandbox" || profile.mode === "carrier-production") &&
      profile.enabled &&
      profile.transport !== "tls"
    ) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["transport"],
        message: "carrier profiles require SIP TLS transport",
      });
    }
    if (profile.mode === "carrier-production" && profile.mediaPolicy === "rtp") {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["mediaPolicy"],
        message: "carrier-production forbids unencrypted RTP media policy",
      });
    }
  });

export type TelecomDeploymentProfile = z.infer<typeof telecomProfileSchema>;

export function parseTelecomProfile(raw: unknown): TelecomDeploymentProfile {
  return telecomProfileSchema.parse(raw);
}

export function createDisabledProfile(deploymentId = "default"): TelecomDeploymentProfile {
  return parseTelecomProfile({
    deploymentId,
    mode: "disabled" satisfies TelecomMode,
    enabled: false,
  });
}

export function createLocalLabProfile(deploymentId = "local-lab"): TelecomDeploymentProfile {
  return parseTelecomProfile({
    deploymentId,
    mode: "local-lab",
    enabled: true,
    sipServer: "sip:kamailio.lab.internal:5060",
    transport: "udp",
    authMethod: "digest",
    mediaPolicy: "rtp",
    allowedDestinationPatterns: ["^10\\d{2}$", "^sip:10\\d{2}@lab\\.internal$"],
    allowedCallerIds: ["1001", "1002", "app-lab"],
    rateLimitPerMinute: 20,
    destinationVelocityPerMinute: 10,
    maxConcurrentCalls: 4,
    maxDurationSec: 300,
    maxSpendMicrosPerDay: 0,
    emergencyRoutingEnabled: false,
  });
}

export function createPrivatePbxProfile(
  sipServer: string,
  allowedPatterns: string[] = ["^[2-9]\\d{3}$"],
  deploymentId = "private-pbx",
): TelecomDeploymentProfile {
  return parseTelecomProfile({
    deploymentId,
    mode: "private-pbx",
    enabled: Boolean(sipServer),
    sipServer,
    transport: "tls",
    authMethod: "ephemeral-token",
    mediaPolicy: "srtp-required",
    allowedDestinationPatterns: allowedPatterns,
    rateLimitPerMinute: 15,
    destinationVelocityPerMinute: 6,
    maxConcurrentCalls: 5,
    maxDurationSec: 1800,
    emergencyRoutingEnabled: false,
  });
}
