import asyncio
import importlib.machinery
import importlib.util
import json
import unittest


def load_astra_lan():
    loader = importlib.machinery.SourceFileLoader("astra_lan", "scripts/astra-lan")
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


class FakeWriter:
    def __init__(self):
        self.messages = []

    def write(self, data):
        size = int.from_bytes(data[:4], "big")
        self.messages.append(json.loads(data[4:4 + size]))

    async def drain(self):
        pass

    def is_closing(self):
        return False

    def close(self):
        pass

    async def wait_closed(self):
        pass


class AstraLanControlTests(unittest.IsolatedAsyncioTestCase):
    async def test_host_grant_revokes_previous_guest_and_allows_requested_guest(self):
        astra_lan = load_astra_lan()
        room = astra_lan.RoomServer({"s": "secret"}, "room", ".", [])
        previous = FakeWriter()
        requested = FakeWriter()
        room.clients = {"previous": previous, "requested": requested}
        room.controller = "previous"
        room.pending_control = {"requested": "Co-worker"}

        await room.grant_control("requested")

        self.assertEqual(room.controller, "requested")
        self.assertEqual(previous.messages, [{"type": "control_revoked"}])
        self.assertEqual(requested.messages, [{"type": "control", "participant": "requested"}])
        self.assertEqual(room.pending_control, {})

        await room.revoke_control()

        self.assertIsNone(room.controller)
        self.assertEqual(requested.messages[-1], {"type": "control_revoked"})


if __name__ == "__main__":
    unittest.main()
