import http from "node:http";
import type { AddressInfo } from "node:net";
import { Server } from "socket.io";
import WebSocket from "ws";

describe("Graceful shutdown", () => {
  it("closes active sockets and drains the HTTP server cleanly", async () => {
    const server = http.createServer((req, res) => {
      if (req.url === "/health") {
        res.writeHead(200, { "Content-Type": "application/json" });
        res.end(JSON.stringify({ ok: true }));
        return;
      }
      res.writeHead(404);
      res.end();
    });
    const io = new Server(server, {
      pingInterval: 25_000,
      pingTimeout: 20_000,
      maxHttpBufferSize: 1_048_576,
    });

    await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", () => resolve()));
    const { port } = server.address() as AddressInfo;

    const healthRes = await fetch(`http://127.0.0.1:${port}/health`);
    expect(healthRes.status).toBe(200);

    const ws = new WebSocket(`ws://127.0.0.1:${port}/socket.io/?EIO=4&transport=websocket`);
    await new Promise<void>((resolve, reject) => {
      ws.once("open", () => resolve());
      ws.once("error", reject);
    });

    const wsClosed = new Promise<void>((resolve) => {
      ws.once("close", () => resolve());
    });

    const startedAt = Date.now();
    await new Promise<void>((resolve) => io.close(() => resolve()));
    await new Promise<void>((resolve) => server.close(() => resolve()));
    await wsClosed;
    const drainMs = Date.now() - startedAt;

    expect(drainMs).toBeLessThan(5_000);
    expect(server.listening).toBe(false);
    await expect(fetch(`http://127.0.0.1:${port}/health`)).rejects.toThrow();
  });
});
