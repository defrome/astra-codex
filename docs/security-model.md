# Security Model

## Product boundary

One host runs a single Codex session inside an isolated runner. A trusted guest
can view its terminal and, when granted the control lease, send keyboard input
to that same PTY. This is collaboration on one runtime, not repository sharing.

The guest can copy any source or output displayed in the terminal. That is an
intentional consequence of full terminal collaboration and is limited by the
employee trust boundary, not by software.

## Protected host assets

The host's normal macOS account is outside the shared terminal boundary. The
runner must not receive any of these assets:

- the host home directory;
- Keychain items;
- `.ssh`, SSH agent sockets, or Git credential helpers;
- the original checkout's `.git/config` or remotes;
- cloud sync directories and unrelated repositories.

The host stages a dedicated working copy for the room. It has no configured Git
remote. The host reviews and imports its changes through a local patch or Git
bundle after the room ends.

## Runner requirements

The production runner will be a dedicated VM or container, not a child shell of
the host app. It must mount only the staged working copy and a minimal Codex
runtime, run under an unprivileged account, and deny all egress except endpoints
required by Codex. The Codex account used in this runner must be a dedicated
service account, never the host user's personal credentials.

Raw terminal control must never be attached to the host's normal shell. Doing
so would allow a guest to run `cat ~/.ssh/...`, use an SSH agent, or push to Git
remotes regardless of any application-level access controls.

## LAN pairing

The host creates a room invite containing a 256-bit random secret and the
SHA-256 fingerprint of a short-lived TLS certificate. The guest pins that
certificate before presenting the secret. The bridge stores only the secret's
SHA-256 commitment. A joined guest has no filesystem protocol and no repository
API; the only guest-to-host payloads are control-lease requests and terminal
input events.

The host is the source of truth for terminal dimensions and screen state. Guests
cannot resize the PTY. At most one participant can hold the input-control lease.
The host can revoke or preempt it immediately.
