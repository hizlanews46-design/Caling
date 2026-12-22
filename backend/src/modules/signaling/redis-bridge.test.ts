import { EventEmitter } from "node:events";
import http from "node:http";
import type { AddressInfo } from "node:net";
import { Server } from "socket.io";
import WebSocket from "ws";
import type { RedisLike } from "../../lib/redis.js";
import { createSignalingBridge } from "./redis-bridge.js";
import { selectGroupCallTopology } from "../calls/group-call.adapter.js";

function createTestPubSub(bus: EventEmitter): RedisLike {
  const emitter = new EventEmitter();
  const handlers = new Map<string, (msg: string) => void>();
  return {
    get: async () => null,
    set: async () => "OK",
    del: async () => 0,
    incr: async () => 1,
    expire: async () => 1,
    ttl: async () => -1,
    keys: async () => [],
    rpush: async () => 0,
    lpop: async () => null,
    ltrim: async () => "OK",
    lrange: async () => [],
    publish: async (channel: string, message: string) => {
      const count = bus.listenerCount(channel);
      bus.emit(channel, message);
      return count;
    },
    subscribe: async (channel: string) => {
      const h = (msg: string) => emitter.emit("message", channel, msg);
      handlers.set(channel, h);
      bus.on(channel, h);
      return handlers.size;
    },
    unsubscribe: async (channel?: string) => {
      if (channel && handlers.has(channel)) {
        bus.off(channel, handlers.get(channel)!);
        handlers.delete(channel);
      }
      return handlers.size;
    },
    on: (event: string, listener: (...args: any[]) => void) => emitter.on(event, listener),
    quit: async () => {
      for (const [ch, h] of handlers.entries()) bus.off(ch, h);
      handlers.clear();
      return "OK";
    },
  };
}

function openClient(port: number, userId: string): Promise<WebSocket> {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${port}/socket.io/?EIO=4&transport=websocket`);
    const timer = setTimeout(() => {
      ws.close();
      reject(new Error(`timeout connecting ${userId}`));
    }, 5_000);

    ws.on("error", (err) => {
      clearTimeout(timer);
      reject(err);
    });
    ws.on("message", (buf) => {
      const msg = buf.toString("utf8");
      if (msg.startsWith("0")) ws.send("40{}");
      else if (msg.startsWith("40")) {
        clearTimeout(timer);
        resolve(ws);
      } else if (msg === "2") ws.send("3");
    });
  });
}

function waitForEvent(ws: WebSocket, eventName: string, timeoutMs = 4_000): Promise<unknown> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`timeout waiting for ${eventName}`)), timeoutMs);
    const handler = (buf: WebSocket.RawData) => {
      const msg = buf.toString("utf8");
      if (msg.startsWith("42")) {
        const parsed = JSON.parse(msg.slice(2)) as [string, unknown];
        if (parsed[0] === eventName) {
          clearTimeout(timer);
          ws.off("message", handler);
          resolve(parsed[1]);
        }
      }
    };
    ws.on("message", handler);
  });
}

describe("Two-instance signaling Redis bridge", () => {
  it("delivers 100% of cross-instance user broadcasts across two Socket.io servers", async () => {
    const bus = new EventEmitter();
    const s1 = http.createServer();
    const s2 = http.createServer();
    const io1 = new Server(s1, { perMessageDeflate: false, allowEIO3: false });
    const io2 = new Server(s2, { perMessageDeflate: false, allowEIO3: false });

    io1.on("connection", (sock) => {
      const uid = sock.handshake.query.uid as string | undefined;
      if (uid) sock.join(`user:${uid}`);
    });
    io2.on("connection", (sock) => {
      const uid = sock.handshake.query.uid as string | undefined;
      if (uid) sock.join(`user:${uid}`);
    });

    const bridge1 = await createSignalingBridge(io1, {
      enabled: true,
      instanceId: "node-1",
      publisher: createTestPubSub(bus),
      subscriber: createTestPubSub(bus),
    });
    const bridge2 = await createSignalingBridge(io2, {
      enabled: true,
      instanceId: "node-2",
      publisher: createTestPubSub(bus),
      subscriber: createTestPubSub(bus),
    });

    await new Promise<void>((r) => s1.listen(0, "127.0.0.1", () => r()));
    await new Promise<void>((r) => s2.listen(0, "127.0.0.1", () => r()));
    const port1 = (s1.address() as AddressInfo).port;
    const port2 = (s2.address() as AddressInfo).port;

    const total = 20;
    const receivers: WebSocket[] = [];
    const waitPromises: Promise<unknown>[] = [];

    try {
      for (let i = 0; i < total; i += 1) {
        const ws = await new Promise<WebSocket>((resolve, reject) => {
          const client = new WebSocket(
            `ws://127.0.0.1:${port2}/socket.io/?EIO=4&transport=websocket&uid=user-${i}`,
          );
          client.on("error", reject);
          client.on("message", (buf) => {
            const msg = buf.toString("utf8");
            if (msg.startsWith("0")) client.send("40{}");
            else if (msg.startsWith("40")) resolve(client);
          });
        });
        receivers.push(ws);
        waitPromises.push(waitForEvent(ws, "message:incoming"));
      }

      for (let i = 0; i < total; i += 1) {
        await bridge1.emitToUser(`user-${i}`, "message:incoming", { seq: i });
      }

      const received = await Promise.all(waitPromises);
      expect(received).toHaveLength(total);
      received.forEach((item, idx) => expect(item).toEqual({ seq: idx }));

      const senderSock = await openClient(port1, "unused");
      await new Promise<void>((r) => {
        senderSock.once("close", () => r());
        senderSock.close();
      });
    } finally {
      await Promise.all(
        receivers.map(
          (ws) =>
            new Promise<void>((resolve) => {
              if (ws.readyState === WebSocket.CLOSED) return resolve();
              ws.once("close", () => resolve());
              ws.close();
            }),
        ),
      );
      await bridge1.stop();
      await bridge2.stop();
      await new Promise<void>((r) => io1.close(() => r()));
      await new Promise<void>((r) => io2.close(() => r()));
      await new Promise<void>((r) => s1.close(() => r()));
      await new Promise<void>((r) => s2.close(() => r()));
    }
  });
});

describe("Group call topology selector", () => {
  it("uses P2P mesh for <=4 participants and SFU adapter behind feature flag for >4", () => {
    expect(selectGroupCallTopology(4, { sfuEnabled: true, sfuProvider: "livekit" }).topology).toBe("mesh");
    expect(selectGroupCallTopology(5, { sfuEnabled: false, sfuProvider: "livekit" }).topology).toBe("mesh");
    expect(selectGroupCallTopology(5, { sfuEnabled: true, sfuProvider: "livekit" })).toMatchObject({
      topology: "sfu",
      provider: "livekit",
      sfuEnabled: true,
    });
    expect(selectGroupCallTopology(8, { sfuEnabled: true, sfuProvider: "mediasoup" })).toMatchObject({
      topology: "sfu",
      provider: "mediasoup",
      sfuEnabled: true,
    });
  });
});
