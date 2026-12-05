import asyncio, json, os, sys, unittest
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import tcp_gate


class TcpGateTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        async def echo(reader, writer):
            while data := await reader.read(1024):
                writer.write(data)
                await writer.drain()
            writer.close()
        self.upstream = await asyncio.start_server(echo, "127.0.0.1", 0)
        port = self.upstream.sockets[0].getsockname()[1]
        self.gate = tcp_gate.Gate(f"127.0.0.1:{port}")
        self.listen = await asyncio.start_server(self.gate.on_client, "127.0.0.1", 0)
        self.control = await asyncio.start_server(self.gate.on_control, "127.0.0.1", 0)

    async def asyncTearDown(self):
        for server in (self.listen, self.control, self.upstream):
            server.close()

    def port(self, server):
        return server.sockets[0].getsockname()[1]

    async def command(self, method, path):
        reader, writer = await asyncio.open_connection("127.0.0.1", self.port(self.control))
        writer.write(f"{method} {path} HTTP/1.1\r\nHost: x\r\n\r\n".encode())
        await writer.drain()
        answer = await reader.read()
        writer.close()
        head, _, body = answer.partition(b"\r\n\r\n")
        return int(head.split()[1]), json.loads(body) if body else None

    async def roundtrip(self):
        reader, writer = await asyncio.open_connection("127.0.0.1", self.port(self.listen))
        try:
            writer.write(b"hello")
            await writer.drain()
            return await asyncio.wait_for(reader.read(5), 2)
        except ConnectionError:
            return b""  # refused: the gate closed it
        finally:
            writer.close()

    async def test_bytes_pass_until_down_and_again_after_up(self):
        self.assertEqual(await self.roundtrip(), b"hello")
        self.assertEqual(await self.command("POST", "/down"), (200, {"up": False, "connections": 0}))
        self.assertEqual(await self.roundtrip(), b"")  # closed at once
        self.assertEqual((await self.command("POST", "/up"))[1]["up"], True)
        self.assertEqual(await self.roundtrip(), b"hello")

    async def test_down_closes_open_connections(self):
        reader, writer = await asyncio.open_connection("127.0.0.1", self.port(self.listen))
        writer.write(b"a")
        await writer.drain()
        self.assertEqual(await reader.read(1), b"a")
        self.assertEqual((await self.command("GET", "/state"))[1]["connections"], 1)
        await self.command("POST", "/down")
        self.assertEqual(await asyncio.wait_for(reader.read(1), 2), b"")
        writer.close()

    async def test_unknown_control_path(self):
        self.assertEqual((await self.command("GET", "/nope"))[0], 404)


if __name__ == "__main__":
    unittest.main()
