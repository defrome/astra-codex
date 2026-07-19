import SwiftUI

/// Native controls for creating, sharing, and joining an isolated Astra room.
struct AstraRoomSheet: View {
    @Bindable var coordinator: AstraRoomCoordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            Divider()
            hostForm
            status
            if coordinator.isPrepared { inviteSection }
            if coordinator.isRunning { controlRequests }
            Divider()
            guestSection
            footer
        }
        .padding(24)
        .frame(width: 620)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "person.2.badge.gearshape")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.green)
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "astraRoom.title", defaultValue: "Astra Room"))
                    .font(.title2.weight(.semibold))
                Text(String(localized: "astraRoom.subtitle", defaultValue: "Share an isolated Codex workspace on your LAN. The host’s regular shell is never shared."))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var hostForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "astraRoom.host.title", defaultValue: "Host room"))
                .font(.headline)
            TextField(String(localized: "astraRoom.host.repository", defaultValue: "Clean Git repository path"), text: $coordinator.sourcePath)
            HStack {
                TextField(String(localized: "astraRoom.host.roomID", defaultValue: "Room ID"), text: $coordinator.roomID)
                TextField(String(localized: "astraRoom.host.lanAddress", defaultValue: "LAN address or hostname"), text: $coordinator.lanHost)
                TextField(String(localized: "astraRoom.host.port", defaultValue: "Port"), text: $coordinator.port)
                    .frame(width: 72)
            }
            HStack {
                Button(String(localized: "astraRoom.action.prepare", defaultValue: "Prepare room")) {
                    coordinator.prepare()
                }
                .disabled(coordinator.isWorking || coordinator.isPrepared)
                Button(String(localized: "astraRoom.action.buildRuntime", defaultValue: "Build isolated runtime")) {
                    coordinator.buildRuntime()
                }
                .disabled(coordinator.isWorking || coordinator.isRunning)
                if coordinator.isRunning {
                    Button(String(localized: "astraRoom.action.stop", defaultValue: "Stop host"), role: .destructive) {
                        coordinator.stopHost()
                    }
                } else {
                    Button(String(localized: "astraRoom.action.start", defaultValue: "Start host")) {
                        coordinator.startHost()
                    }
                    .disabled(coordinator.isWorking || !coordinator.isPrepared)
                }
            }
        }
    }

    private var status: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            Text(coordinator.statusText)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }

    private var inviteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "astraRoom.invite.title", defaultValue: "Trusted invite"))
                .font(.headline)
            Text(coordinator.invite)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(3)
            Button(String(localized: "astraRoom.action.copyInvite", defaultValue: "Copy invite")) {
                coordinator.copyInvite()
            }
        }
    }

    private var guestSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "astraRoom.guest.title", defaultValue: "Join a room"))
                .font(.headline)
            Text(String(localized: "astraRoom.guest.description", defaultValue: "A guest session opens in Terminal and connects only to the TLS-pinned room from this invite."))
                .font(.caption)
                .foregroundStyle(.secondary)
            if coordinator.isLocalInviteAwaitingHost {
                Text(String(localized: "astraRoom.guest.startHostFirst", defaultValue: "Start the host before joining this local room."))
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            TextField(String(localized: "astraRoom.guest.invite", defaultValue: "Astra invite"), text: $coordinator.guestInvite, axis: .vertical)
                .lineLimit(2...4)
            HStack {
                TextField(String(localized: "astraRoom.guest.name", defaultValue: "Guest name"), text: $coordinator.guestName)
                Button(String(localized: "astraRoom.action.join", defaultValue: "Open guest terminal")) {
                    coordinator.openGuestTerminal()
                }
                .disabled(!coordinator.canOpenGuestTerminal)
            }
        }
    }

    private var controlRequests: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "astraRoom.control.title", defaultValue: "Co-worker control"))
                .font(.headline)
            if coordinator.controlRequests.isEmpty {
                Text(String(localized: "astraRoom.control.none", defaultValue: "No co-worker is requesting control."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(coordinator.controlRequests) { request in
                    HStack {
                        Text(String(format: String(localized: "astraRoom.control.request", defaultValue: "%@ requests control."), request.name))
                        Spacer()
                        Button(String(localized: "astraRoom.action.grantControl", defaultValue: "Grant control")) {
                            coordinator.grantControl(to: request)
                        }
                    }
                }
            }
            if coordinator.hasGrantedControl {
                Button(String(localized: "astraRoom.action.revokeControl", defaultValue: "Revoke control"), role: .destructive) {
                    coordinator.revokeControl()
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            if coordinator.isPrepared && !coordinator.isRunning {
                Button(String(localized: "astraRoom.action.discard", defaultValue: "Discard room"), role: .destructive) {
                    coordinator.discardRoom()
                }
                .disabled(coordinator.isWorking)
            }
            Spacer()
            Button(String(localized: "astraRoom.action.done", defaultValue: "Done")) {
                dismiss()
            }
        }
    }

    private var statusColor: Color {
        switch coordinator.state {
        case .idle: .secondary
        case .working: .orange
        case .prepared: .yellow
        case .running: .green
        case .failed: .red
        }
    }
}
