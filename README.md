<h1 align="center">Astra Codex</h1>
<p align="center">A native macOS shared terminal designed around Codex.</p>

## What is Astra Codex?

Astra Codex is a local-first terminal workspace for running and sharing Codex sessions. It keeps the native terminal layout, panes, tabs, and collaboration-oriented interface from its upstream base while Astra replaces upstream account, analytics, update, and cloud-service dependencies.

- **Codex-first workflow** — Codex is the primary coding-agent integration and session surface.
- **Shared terminal foundation** — The terminal UI and collaboration primitives are being connected to Astra's isolated runner and LAN pairing model rather than an upstream hosted account.
- **Native macOS app** — Swift and AppKit on [libghostty](https://github.com/ghostty-org/ghostty), with GPU-accelerated terminal rendering.

## Start a shared Codex room

Shared rooms run Codex in a Docker-isolated copy of a clean Git worktree. The
guest receives terminal frames only; the host's macOS home, Keychain, Git
remotes, and normal shell are never part of the room.

```sh
# One-time prerequisites: Docker Desktop must be running.
scripts/astra-runner build-images

# Stage a clean committed repository for a room and verify its isolation.
scripts/astra-runner stage --room team-demo --source /absolute/path/to/project
scripts/astra-runner audit --room team-demo

# Sign in to Codex using the room's isolated Docker volume.
scripts/astra-runner login --room team-demo

# Create a short-lived pinned TLS identity for this room.
mkdir -p Runtime/tls
openssl req -x509 -newkey ed25519 -nodes -days 7 \
  -keyout Runtime/tls/team-demo.key \
  -out Runtime/tls/team-demo.crt \
  -subj '/CN=astra-lan-room'

# Print a one-time invite. Replace the host address with your LAN address.
scripts/astra-lan create-invite \
  --host 192.168.1.10 \
  --certificate Runtime/tls/team-demo.crt

# Keep this running while the room is active.
scripts/astra-lan serve --room team-demo --invite '<printed invite>' \
  --certificate Runtime/tls/team-demo.crt \
  --key Runtime/tls/team-demo.key
```

On the trusted guest Mac:

```sh
scripts/astra-lan join --name 'Teammate' --invite '<invite>'
```

Each guest starts as a viewer and requests control. The host grants or revokes
the single input lease from the Astra Room sheet, so only the approved
co-worker can type into the shared Codex terminal.
When the room ends, export the patch for review, apply it only after review,
and then destroy the room:

```sh
scripts/astra-runner export-patch --room team-demo --output /safe/path/team-demo.patch
swift run astra-host apply-patch --patch /safe/path/team-demo.patch --repo /absolute/path/to/project
scripts/astra-runner destroy --room team-demo
```

See [`docs/lan-tls-pty-bridge.md`](docs/lan-tls-pty-bridge.md) and
[`docs/security-model.md`](docs/security-model.md) for the transport and
security limits.

## License

Astra Codex is distributed under [GPL-3.0-or-later](LICENSE). It is a derivative
work based on [cmux](https://github.com/manaflow-ai/cmux). The upstream copyright
and license notices are preserved in [LICENSE](LICENSE).
