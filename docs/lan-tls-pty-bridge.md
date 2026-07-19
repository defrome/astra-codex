# LAN TLS And PTY Bridge

## Purpose

`scripts/astra-lan` is the first runnable Astra guest transport. It follows the
same separation used by Mosaic's terminal architecture: the network transport
only moves terminal bytes, while the terminal runtime remains an independent
PTY-backed process. Astra deliberately omits Mosaic account authentication,
cloud relay, and persistent device identity.

The host starts one isolated `astra-runner` session in a local pseudoterminal.
The helper exposes that PTY only through a TLS 1.3 listener. A guest connects
using a versioned `astra://join` invite, pins the host certificate from that
invite, proves possession of the 256-bit room secret, then receives terminal
bytes and may request the one active input controller slot.

## Certificate

Create a short-lived self-signed certificate on the host. The private key
never leaves the host; send only the printed invite to a trusted guest.

```sh
mkdir -p Runtime/tls
openssl req -x509 -newkey ed25519 -nodes -days 7 \
  -keyout Runtime/tls/astra-room.key \
  -out Runtime/tls/astra-room.crt \
  -subj '/CN=astra-lan-room'
```

## Host Workflow

First stage and audit the isolated room as described in the main README. Then
make the pinned invite and start the bridge.

```sh
scripts/astra-lan create-invite \
  --host 192.168.1.10 \
  --certificate Runtime/tls/astra-room.crt

scripts/astra-lan serve \
  --room team-demo \
  --invite 'astra://join?...' \
  --certificate Runtime/tls/astra-room.crt \
  --key Runtime/tls/astra-room.key
```

Pass Codex arguments after `--`, for example `-- --resume`. The host command
must remain running for the room. It starts `scripts/astra-runner start`, so
Docker Desktop, built runner images, and a staged room are required.

## Guest Workflow

The guest needs Python 3 and the invite, but never receives the certificate
private key, host checkout, Docker socket, or Codex credentials.

```sh
scripts/astra-lan join --name Worker --invite 'astra://join?...'
```

The client switches its terminal to raw mode while connected and restores it
on exit. It verifies the SHA-256 fingerprint of the TLS leaf certificate
against the value embedded in the invite before sending the room secret.

## Protocol And Limits

- TLS is forced to TLS 1.3.
- The binary transport is a 4-byte big-endian length followed by one JSON
  message, capped at 1 MiB.
- Terminal input and output are Base64 inside the JSON envelope; a guest has
  no filesystem, Git, shell, or Docker API.
- The host retains at most 1 MiB of terminal tail for late joiners.
- Guests are read-only until they request control and the host explicitly grants
  the single input lease from the Astra Room sheet. The host can revoke it at
  any time.
- The runner is still the Docker-isolated workspace described in
  `docs/security-model.md`; the LAN bridge never attaches to the host shell.

## Current Scope

This is an interactive terminal client, not the future macOS graphical
renderer. It intentionally has no resize protocol, reconnect persistence,
multiple-room discovery, or host-side UI for preempting a guest. Do not expose
the TLS port beyond the trusted LAN, and rotate the certificate and invite for
every room.
