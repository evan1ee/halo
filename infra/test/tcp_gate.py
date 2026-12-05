#!/usr/bin/env python3
"""A TCP pass-through a test can close and open again: a federation outage between two homeservers (V-COIN-FED-1).

    infra/test/tcp_gate.py --listen 8448 --upstream synapse1:8448 [--control 8119] [--bind 0.0.0.0]

Bytes pass unread (federation is TLS). Control (HTTP, no authentication, local tests only):
    POST /down   close every open connection and refuse new ones      POST /up   accept again
    GET  /state  {"up": true|false, "connections": n}
Standard library only.
"""
import argparse, asyncio, json


class Gate:
    def __init__(self, upstream):
        self.host, port = upstream.rsplit(":", 1)
        self.port = int(port)
        self.up = True
        self.open = set()

    async def on_client(self, reader, writer):
        if not self.up:
            writer.close()
            return
        try:
            up_reader, up_writer = await asyncio.open_connection(self.host, self.port)
        except OSError:
            writer.close()
            return
        pair = (writer, up_writer)
        self.open.add(pair)

        async def pipe(source, sink):
            try:
                while data := await source.read(65536):
                    sink.write(data)
                    await sink.drain()
            except (ConnectionError, asyncio.CancelledError):
                pass
            finally:
                sink.close()

        await asyncio.gather(pipe(reader, up_writer), pipe(up_reader, writer))
        self.open.discard(pair)

    def set(self, up):
        self.up = up
        if not up:
            for client, upstream in list(self.open):
                client.close()
                upstream.close()
            self.open.clear()

    async def on_control(self, reader, writer):
        try:
            first = (await reader.readuntil(b"\r\n\r\n")).decode("latin-1").split("\r\n")[0]
        except (asyncio.IncompleteReadError, asyncio.LimitOverrunError, ConnectionError):
            writer.close()
            return
        method, path = (first.split(" ") + ["", ""])[:2]
        status = 200
        if method == "POST" and path == "/down":
            self.set(False)
        elif method == "POST" and path == "/up":
            self.set(True)
        elif not (method == "GET" and path == "/state"):
            status = 404
        body = json.dumps({"up": self.up, "connections": len(self.open)}).encode()
        writer.write(f"HTTP/1.1 {status} {'OK' if status == 200 else 'Not Found'}\r\nContent-Type: application/json\r\n"
                     f"Content-Length: {len(body)}\r\nConnection: close\r\n\r\n".encode() + body)
        await writer.drain()
        writer.close()


async def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--listen", type=int, default=8448)
    parser.add_argument("--control", type=int, default=8119)
    parser.add_argument("--upstream", required=True)
    parser.add_argument("--bind", default="127.0.0.1")
    args = parser.parse_args()
    gate = Gate(args.upstream)
    servers = [await asyncio.start_server(gate.on_client, args.bind, args.listen),
               await asyncio.start_server(gate.on_control, args.bind, args.control)]
    async with servers[0], servers[1]:
        await asyncio.gather(*(server.serve_forever() for server in servers))


if __name__ == "__main__":
    asyncio.run(main())
