import asyncio
import os

DEFAULT_ALLOWED_HOSTS = {"api.openai.com", "auth.openai.com", "chatgpt.com"}
MAX_HEADER_BYTES = 16 * 1024


def allowed_hosts():
    configured = os.environ.get("ASTRA_ALLOWED_EGRESS_HOSTS", "")
    if not configured:
        return DEFAULT_ALLOWED_HOSTS
    return {host.strip().lower() for host in configured.split(",") if host.strip()}


async def tunnel(reader, writer, target_reader, target_writer):
    async def copy(source, destination):
        try:
            while data := await source.read(64 * 1024):
                destination.write(data)
                await destination.drain()
        finally:
            destination.close()

    await asyncio.gather(copy(reader, target_writer), copy(target_reader, writer))


async def handle_client(reader, writer):
    try:
        request = await reader.readuntil(b"\r\n\r\n")
        if len(request) > MAX_HEADER_BYTES:
            raise ValueError("request headers exceed limit")
        line = request.split(b"\r\n", 1)[0].decode("ascii")
        method, authority, version = line.split(" ", 2)
        if method != "CONNECT" or version != "HTTP/1.1":
            raise ValueError("only HTTP CONNECT is permitted")
        host, separator, port_text = authority.rpartition(":")
        if not separator or not host or port_text != "443":
            raise ValueError("only HTTPS port 443 is permitted")
        if host.lower() not in allowed_hosts():
            raise ValueError("destination is not allowlisted")
        target_reader, target_writer = await asyncio.open_connection(host, 443)
        writer.write(b"HTTP/1.1 200 Connection Established\r\n\r\n")
        await writer.drain()
        await tunnel(reader, writer, target_reader, target_writer)
    except (ValueError, UnicodeDecodeError, asyncio.IncompleteReadError):
        writer.write(b"HTTP/1.1 403 Forbidden\r\nConnection: close\r\n\r\n")
        await writer.drain()
    except OSError:
        writer.write(b"HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\n\r\n")
        await writer.drain()
    finally:
        writer.close()
        await writer.wait_closed()


async def main():
    server = await asyncio.start_server(handle_client, "0.0.0.0", 3128)
    async with server:
        await server.serve_forever()


asyncio.run(main())
