import { env } from "../../config/env.js";

export type GroupCallTopology = "mesh" | "sfu";

export interface GroupCallPlan {
  topology: GroupCallTopology;
  provider: "p2p-mesh" | "livekit" | "mediasoup";
  maxParticipants: number;
  sfuEnabled: boolean;
  reason: string;
}

export interface SfuSessionRequest {
  roomId: string;
  userId: string;
  participantCount: number;
}

export interface SfuSessionResult {
  configured: boolean;
  provider: "none" | "livekit" | "mediasoup";
  endpoint?: string;
  message: string;
}

/**
 * Decides whether a group call runs over peer-to-peer full mesh (<=4 peers)
 * or routes through an external SFU adapter (>4 peers, feature-flagged).
 * Media never traverses the Node.js signaling process.
 */
export function selectGroupCallTopology(
  participantCount: number,
  options: {
    maxMeshParticipants?: number;
    sfuEnabled?: boolean;
    sfuProvider?: "none" | "livekit" | "mediasoup";
  } = {},
): GroupCallPlan {
  const count = Math.max(1, Math.floor(participantCount));
  const maxMesh = options.maxMeshParticipants ?? env.SFU_MAX_MESH_PARTICIPANTS;
  const sfuEnabled = options.sfuEnabled ?? env.ENABLE_SFU_GROUP_CALLS;
  const sfuProvider = options.sfuProvider ?? env.SFU_PROVIDER;

  if (count <= maxMesh) {
    return {
      topology: "mesh",
      provider: "p2p-mesh",
      maxParticipants: maxMesh,
      sfuEnabled: false,
      reason: `Participant count (${count}) is within P2P mesh ceiling (${maxMesh}).`,
    };
  }

  if (sfuEnabled && sfuProvider !== "none") {
    return {
      topology: "sfu",
      provider: sfuProvider,
      maxParticipants: 64,
      sfuEnabled: true,
      reason: `Participant count (${count}) exceeds mesh ceiling (${maxMesh}); routing to ${sfuProvider} SFU.`,
    };
  }

  return {
    topology: "mesh",
    provider: "p2p-mesh",
    maxParticipants: maxMesh,
    sfuEnabled: false,
    reason: `SFU is disabled; cap group calls at ${maxMesh} peers or enable ENABLE_SFU_GROUP_CALLS with a configured SFU_PROVIDER.`,
  };
}

export interface SfuAdapter {
  createSession(req: SfuSessionRequest): Promise<SfuSessionResult>;
}

/**
 * External SFU adapter for LiveKit or mediasoup media servers.
 * Live token minting activates only once ENABLE_SFU_GROUP_CALLS=true and real
 * provider credentials are supplied via environment variables.
 */
export const sfuAdapter: SfuAdapter = {
  async createSession(_req: SfuSessionRequest): Promise<SfuSessionResult> {
    if (!env.ENABLE_SFU_GROUP_CALLS || env.SFU_PROVIDER === "none") {
      return {
        configured: false,
        provider: "none",
        message: "SFU adapter disabled; set ENABLE_SFU_GROUP_CALLS=true and SFU_PROVIDER=livekit|mediasoup.",
      };
    }
    if (env.SFU_PROVIDER === "livekit") {
      const configured = Boolean(env.LIVEKIT_URL && env.LIVEKIT_API_KEY && env.LIVEKIT_API_SECRET);
      return {
        configured,
        provider: "livekit",
        endpoint: configured ? env.LIVEKIT_URL : undefined,
        message: configured
          ? "LiveKit SFU configured externally (mint room tokens via livekit-server-sdk)."
          : "Missing LIVEKIT_URL, LIVEKIT_API_KEY, or LIVEKIT_API_SECRET.",
      };
    }
    return {
      configured: false,
      provider: "mediasoup",
      message: "mediasoup SFU requires an external mediasoup worker cluster.",
    };
  },
};
