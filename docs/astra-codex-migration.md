# Astra Codex migration baseline

The macOS terminal application in this repository is a GPL-3.0-or-later
derivative of Mosaic. Its terminal renderer, workspace layout, panes, tabs,
Codex app-server integration, native visual design, and test suite are now the
starting point for Astra Codex.

## Active product boundary

The application starts in local-only mode:

- no Mosaic account or browser sign-in is started;
- no Mosaic Cloud VM, device registry, push, presence, or paired-device client
  is configured;
- account settings and the sidebar account control are not exposed;
- automatic update configuration and upstream telemetry are disabled.

Legacy auth and cloud source files remain temporarily while the app target is
recomposed around Astra services. They are not an active launch dependency and
must not be re-enabled as a shortcut for sharing sessions.

## Shared-terminal direction

The target is an Astra room backed by the existing isolated Codex runner and
LAN pairing model, not a hosted Mosaic account. The implementation sequence is:

1. expose room creation, joining, observer presence, and control hand-off in
   the native terminal UI;
2. route terminal frames only through Astra's authenticated LAN transport;
3. connect each room to an isolated Codex runner and import the reviewed patch
   into the host repository only after the room ends;
4. replace the dormant Mosaic relay/backend adapters with Astra-owned service
   interfaces, then delete their source and package references.

Codex is the primary agent integration. Claude Code-specific controls and
copy are migration cleanup work, not a new product surface.

## License

The source keeps the upstream GPL-3.0-or-later terms and attribution in
[`LICENSE`](../LICENSE). The prior local MIT replacement is not used because a
derivative of GPL-licensed code must remain GPL-compatible.
