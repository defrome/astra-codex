# Astra Codex

A private, LAN-first shared terminal for one Codex session. It is a clean-room
project and does not contain Mosaic code or depend on Mosaic, Cloudflare, Stack,
or Clerk.

## Current status

Implemented:

- host-created, versioned LAN invite link with a 256-bit pairing secret;
- host-authoritative, single-controller input lease;
- terminal snapshot/diff/input wire contract;
- Docker isolated runner that stages a remote-free working copy;
- internal-only runner network plus a separate allowlist proxy;
- runner audit command and security-policy tests.
- reviewed patch import back into the host repository.
- TLS 1.3 LAN terminal bridge with a pinned host certificate and a PTY-backed
  isolated runner;

Not implemented yet:

- graphical host/guest application UI;
- terminal resize, reconnect persistence, and host-side control preemption UI;

No guest input may be accepted until the host runs Codex through the isolated
runner described below.

## Security boundary

The shared terminal belongs to a dedicated Linux container, never to the host's
normal macOS shell. A trusted guest can read and change everything shown or
available in the staged working copy. The guest cannot reach the host home
directory, Keychain, SSH agent, Git credential helpers, original checkout, or
Git remote because none is mounted into the runner.

This protects the host machine, not source code shown to the trusted employee.
Full terminal access means the employee can copy source displayed by Codex or
read from the staged workspace. Use a dedicated Codex service account in the
runner. Never place a personal OpenAI session, Git token, SSH key, or host
credential in a shared room.

## Runner design

`scripts/astra-runner` creates a room-specific workspace under `Runtime/`.
It accepts only a clean Git worktree and snapshots `HEAD` with `git archive`.
The snapshot excludes the source `.git` directory, all remotes, credential
helpers, hooks, and uncommitted files. The runner initializes a new local Git
repository solely to make a review patch available after the session.

The Codex container has these hardening properties:

- only `/workspace` is bind-mounted from the host, and it is the staged copy;
- Codex state lives in an isolated Docker volume, not the host Keychain;
- it runs as uid `10001`, with a read-only root filesystem, dropped Linux
  capabilities, `no-new-privileges`, bounded CPU/memory/PIDs, and a tmpfs `/tmp`;
- it attaches only to a Docker `--internal` network;
- its sole network peer is `astra-egress`, a second container that allowlists
  HTTPS `CONNECT` destinations before using its separate external network;
- no host home, `.ssh`, SSH agent socket, Docker socket, source `.git`, or Git
  remote is mounted or forwarded; global and system Git configuration are
  disabled inside the container.

The proxy allowlist defaults to `api.openai.com`, `auth.openai.com`, and
`chatgpt.com`. Add a new host only after verifying that Codex needs it; do not
use wildcards. The proxy does not decrypt TLS.

## Prerequisites

- macOS with Docker Desktop running;
- Swift 6 toolchain;
- Git;
- Python 3 and OpenSSL for the LAN TLS bridge;
- a clean source Git worktree at a committed `HEAD`;
- a dedicated Codex account intended for the isolated runner.

Build the two local images once. This downloads the published Node and Python
base images plus the official Codex CLI package.

```sh
scripts/astra-runner build-images
```

## Safe workflow

1. Stage a clean committed project into a room-specific workspace.

```sh
scripts/astra-runner stage --room team-demo --source /absolute/path/to/project
```

2. Verify that the workspace has no remote and the profile is safe.

```sh
scripts/astra-runner audit --room team-demo
```

3. Sign in with the dedicated Codex account. This writes only to the room's
Docker volume, not macOS Keychain or the host user's `~/.codex`.

```sh
scripts/astra-runner login --room team-demo
```

4. Start the isolated Codex terminal. It opens at `/workspace`.

```sh
scripts/astra-runner start --room team-demo
```

5. After the room ends, export a reviewable patch. The host decides whether and
how to apply it to the original repository.

```sh
scripts/astra-runner export-patch --room team-demo --output /safe/path/team-demo.patch
swift run astra-host apply-patch --patch /safe/path/team-demo.patch --repo /absolute/path/to/host-repo
scripts/astra-runner destroy --room team-demo
```

`destroy` deletes the staged workspace, the per-room Codex Docker volume, and
the internal network. Export the patch first.

## Commands

```sh
swift test
swift run astra-host create-room --host 192.168.1.10
swift run astra-host apply-patch --patch /safe/path/team-demo.patch --repo /absolute/path/to/host-repo
scripts/astra-runner build-images
scripts/astra-runner stage --room <id> --source <clean-git-repository>
scripts/astra-runner audit --room <id>
scripts/astra-runner login --room <id>
scripts/astra-runner start --room <id> [-- <codex-arguments>]
scripts/astra-runner export-patch --room <id> --output <patch-path>
scripts/astra-runner destroy --room <id>
scripts/astra-lan create-invite --host <LAN-host> --certificate <certificate.pem>
scripts/astra-lan serve --room <id> --invite <astra-link> --certificate <certificate.pem> --key <private-key.pem>
scripts/astra-lan join --name <display-name> --invite <astra-link>
```

See `docs/lan-tls-pty-bridge.md` for the TLS certificate, host, and guest
workflow. The bridge is intentionally terminal-only; it does not yet provide
a graphical terminal renderer.

The printed Astra room invite contains a secret. Do not paste it into issue
trackers, logs, or untrusted chat. The LAN bridge pins the TLS certificate from
the invite before it presents that secret, then forwards only authorized guest
terminal input to the container PTY.

## Verification report

The initial runner implementation was verified locally on macOS with Docker
Desktop's Linux engine:

- `swift test` passed 8 tests covering invite validation, exclusive input
  leases, host preemption, remote rejection, required secret-path denial, and
  explicit egress allowlists;
- `bash -n scripts/astra-runner` passed;
- the local images built successfully as `astra-codex-runner:local` and
  `astra-codex-egress:local`;
- a temporary clean Git fixture was staged with `git archive`; its staged copy
  passed `audit` with no Git remote and no local credential helper;
- `scripts/astra-runner start --room test-runner -- --version` ran Codex inside
  the hardened runner and reported `codex-cli 0.144.0`;
- a staged file change exported as a normal binary-safe Git patch without any
  remote access;
- destroying the test room removed its workspace, named Codex volume, proxy,
  and internal Docker network; no test Docker resources remained;
- Docker image inspection confirmed that the runner image defaults to uid/gid
  `10001:10001`.

The runner's read-only filesystem prevents Codex from creating optional PATH
aliases. Codex emits a warning for that optional action during `--version`; the
command still completes and the restriction is intentional.

## Remaining security limits

- The Codex service-account session stored in the room's Docker volume is
  readable by commands running as the runner user. Use a dedicated, scoped
  account with no Git, SSH, or personal-product privileges.
- The Docker proxy protects runner egress but is not yet a production audit
  log, rate limiter, or certificate-pinning implementation.
- A LAN guest transport has not been connected yet. Until its TLS pairing and
  PTY bridge exist, do not expose the runner port or forward input remotely.
- The host is responsible for reviewing an exported patch before applying it to
  the original repository.
