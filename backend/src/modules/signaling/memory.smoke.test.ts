import http from "node:http";
import type { AddressInfo } from "node:net";
import { Server } from "socket.io";
import WebSocket from "ws";

jest.mock("../../lib/prisma.js", () => ({
  prisma: {
    user: { update: jest.fn().mockResolvedValue({}) },
  },
}));

jest.mock("./presence.store.js", () => ({
  presenceStore: {
    setOnline: jest.fn().mockResolvedValue(undefined),
    heartbeat: jest.fn().mockResolvedValue(undefined),
    setOffline: jest.fn().mockResolvedValue("u"),
    getSocketId: jest.fn().mockResolvedValue(null),
  },
}));

jest.mock("../auth/token.service.js", () => ({
  tokenService: {
    verifyAccess: (tok: string) => ({ sub: tok, sid: `sid-${tok}`, deviceId: `dev-${tok}` }),
    assertSession: jest.fn().mockResolvedValue(undefined),
  },
}));

jest.mock("../push/fcm.service.js", () => ({
  fcmService: {
    notifyIncomingCall: jest.fn().mockResolvedValue(undefined),
    notifyMissedCall: jest.fn().mockResolvedValue(undefined),
  },
}));

import { attachSignaling } from "./signaling.gateway.js";

function openSocketIoClient(port: number, token: string): Promise<WebSocket> {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${port}/socket.io/?EIO=4&transport=websocket`);
    const timer = setTimeout(() => {
      ws.close();
      reject(new Error(`Timed out connecting socket ${token}`));
    }, 5_000);

    ws.on("error", (err) => {
      clearTimeout(timer);
      reject(err);
    });

    ws.on("message", (buf) => {
      const msg = buf.toString("utf8");
      // Engine.IO open packet -> send Socket.IO connect with auth token
      if (msg.startsWith("0")) {
        ws.send(`40${JSON.stringify({ token })}`);
      } else if (msg.startsWith("40")) {
        clearTimeout(timer);
        resolve(ws);
      } else if (msg === "2") {
        ws.send("3"); // Engine.IO pong
      }
    });
  });
}

describe("Signaling memory smoke test", () => {
  it("keeps RSS well under 400 MB with 50 concurrent WebSocket signaling connections", async () => {
    const server = http.createServer();
    const io = new Server(server, {
      pingInterval: 25_000,
      pingTimeout: 20_000,
      maxHttpBufferSize: 1_048_576,
      perMessageDeflate: false,
      allowEIO3: false,
    });
    attachSignaling(io);

    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", () => resolve()));
    const { port } = server.address() as AddressInfo;

    const clients: WebSocket[] = [];
    const N = 50;
    const rssBeforeMb = process.memoryUsage().rss / (1024 * 1024);

    try {
      const opened = await Promise.all(
        Array.from({ length: N }, (_, i) => openSocketIoClient(port, `mem-user-${i}`)),
      );
      clients.push(...opened);
      for (const ws of clients) {
        ws.send('42["presence:ping"]');
      }
      await new Promise((r) => setTimeout(r, 150));

      const rssAfterMb = process.memoryUsage().rss / (1024 * 1024);
      expect(io.engine.clientsCount).toBe(N);
      expect(rssAfterMb).toBeLessThan(400);
      // Sanity record in test stdout (visible when running with --verbose)
      process.stdout.write(
        `[memory-smoke] N=${N} rssBefore=${rssBeforeMb.toFixed(1)}MB rssAfter=${rssAfterMb.toFixed(1)}MB\n`,
      );
    } finally {
      await Promise.all(
        clients.map(
          (ws) =>
            new Promise<void>((resolve) => {
              if (ws.readyState === WebSocket.CLOSED) {
                resolve();
                return;
              }
              ws.once("close", () => resolve());
              ws.close();
            }),
        ),
      );
      await new Promise<void>((resolve) => io.close(() => resolve()));
      await new Promise<void>((resolve) => server.close(() => resolve()));
    }
  });
});
