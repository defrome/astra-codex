import AppKit
import Foundation
import Observation

/// Coordinates the host and guest room flows shown by the native Astra Room sheet.
@MainActor
@Observable
final class AstraRoomCoordinator {
    struct ControlRequest: Identifiable, Equatable {
        let id: String
        let name: String
    }
    enum State: Equatable {
        case idle
        case working
        case prepared
        case running
        case failed(String)
    }

    var sourcePath = ""
    var roomID = "room-\(String(UUID().uuidString.prefix(8)).lowercased())"
    var lanHost = ""
    var port = "47431"
    var invite = ""
    var guestInvite = ""
    var guestName = NSFullUserName()
    private(set) var state: State = .idle
    private(set) var controlRequests: [ControlRequest] = []
    private(set) var hasGrantedControl = false

    private let locator: AstraRoomProjectLocator
    private let service: AstraRoomProcessService
    private var projectRoot: URL?
    private var certificate: URL?
    private var certificateKey: URL?

    init(locator: AstraRoomProjectLocator = AstraRoomProjectLocator(), service: AstraRoomProcessService = AstraRoomProcessService()) {
        self.locator = locator
        self.service = service
        Task { [weak self, service] in
            let events = await service.hostEvents()
            for await event in events {
                self?.applyHostEvent(event)
            }
        }
    }

    var isWorking: Bool {
        state == .working
    }

    var isPrepared: Bool {
        state == .prepared || state == .running
    }

    var isRunning: Bool {
        state == .running
    }

    var isLocalInviteAwaitingHost: Bool {
        let candidate = guestInvite.trimmingCharacters(in: .whitespacesAndNewlines)
        return !invite.isEmpty && candidate == invite && !isRunning
    }

    var canOpenGuestTerminal: Bool {
        !isWorking
            && !guestInvite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !guestName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !isLocalInviteAwaitingHost
    }

    var statusText: String {
        switch state {
        case .idle:
            return String(localized: "astraRoom.status.idle", defaultValue: "Choose a clean Git repository to prepare an isolated room.")
        case .working:
            return String(localized: "astraRoom.status.working", defaultValue: "Working…")
        case .prepared:
            return String(localized: "astraRoom.status.prepared", defaultValue: "Room prepared. Build the runtime once, then start the host.")
        case .running:
            return String(localized: "astraRoom.status.running", defaultValue: "Room is running. Share the invite only with people you trust.")
        case let .failed(message):
            return message
        }
    }

    func prepare() {
        guard !isPrepared else { return }
        perform { [self] in
            guard let portNumber = validPort else { throw ValidationError.invalidPort }
            guard !sourcePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ValidationError.missingRepository }
            guard !lanHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ValidationError.missingLANHost }
            let root = try locator.locate()
            projectRoot = root
            let stage = try await service.execute(
                executable: "/bin/bash",
                arguments: [root.appendingPathComponent("scripts/astra-runner").path, "stage", "--room", roomID, "--source", sourcePath],
                in: root
            )
            _ = try await service.execute(
                executable: "/bin/bash",
                arguments: [root.appendingPathComponent("scripts/astra-runner").path, "audit", "--room", roomID],
                in: root
            )
            let certificate = try await service.prepareCertificate(roomID: roomID, in: root)
            let inviteResult = try await service.execute(
                executable: "/usr/bin/env",
                arguments: ["python3", root.appendingPathComponent("scripts/astra-lan").path, "create-invite", "--host", lanHost, "--port", String(portNumber), "--certificate", certificate.certificate.path],
                in: root
            )
            guard !stage.standardOutput.isEmpty else { throw ValidationError.preparationFailed }
            self.certificate = certificate.certificate
            certificateKey = certificate.key
            invite = inviteResult.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
            guestInvite = invite
            state = .prepared
        }
    }

    func buildRuntime() {
        perform { [self] in
            let root = try resolvedProjectRoot()
            try await service.buildRuntime(in: root)
            state = .prepared
        }
    }

    func startHost() {
        perform { [self] in
            let root = try resolvedProjectRoot()
            guard let certificate, let certificateKey, !invite.isEmpty else { throw ValidationError.roomNotPrepared }
            try await service.startHost(roomID: roomID, invite: invite, certificate: certificate, key: certificateKey, in: root)
            state = .running
        }
    }

    func stopHost() {
        Task {
            await service.stopHost()
            controlRequests = []
            hasGrantedControl = false
            state = .prepared
        }
    }

    func grantControl(to request: ControlRequest) {
        Task {
            do {
                try await service.grantControl(to: request.id)
                controlRequests.removeAll { $0.id == request.id }
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func revokeControl() {
        Task {
            do {
                try await service.revokeControl()
                hasGrantedControl = false
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func copyInvite() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(invite, forType: .string)
    }

    func openGuestTerminal() {
        perform { [self] in
            let root = try resolvedProjectRoot()
            let inviteToUse = guestInvite.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !inviteToUse.isEmpty else { throw ValidationError.missingInvite }
            let name = guestName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw ValidationError.missingGuestName }
            guard inviteToUse != invite || isRunning else { throw ValidationError.hostNotRunning }
            let command = "cd \(shellQuoted(root.path)) && exec python3 scripts/astra-lan join --invite \(shellQuoted(inviteToUse)) --name \(shellQuoted(name))"
            try await service.openGuestTerminal(command: command, roomID: roomID, in: root)
        }
    }

    func discardRoom() {
        perform { [self] in
            let root = try resolvedProjectRoot()
            await service.stopHost()
            _ = try await service.execute(
                executable: "/bin/bash",
                arguments: [root.appendingPathComponent("scripts/astra-runner").path, "destroy", "--room", roomID],
                in: root
            )
            invite = ""
            guestInvite = ""
            certificate = nil
            certificateKey = nil
            controlRequests = []
            hasGrantedControl = false
            state = .idle
        }
    }

    private var validPort: Int? {
        guard let value = Int(port), (1...65535).contains(value) else { return nil }
        return value
    }

    private func resolvedProjectRoot() throws -> URL {
        if let projectRoot { return projectRoot }
        let root = try locator.locate()
        projectRoot = root
        return root
    }

    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !isWorking else { return }
        let previousState = state
        state = .working
        Task {
            do {
                try await operation()
                if state == .working {
                    state = previousState
                }
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    private func applyHostEvent(_ event: AstraRoomProcessService.HostEvent) {
        switch event {
        case .ready:
            state = .running
        case let .controlRequest(id, name):
            guard !controlRequests.contains(where: { $0.id == id }) else { return }
            controlRequests.append(ControlRequest(id: id, name: name))
        case .controlGranted:
            hasGrantedControl = true
        case .controlRevoked:
            hasGrantedControl = false
        case .stopped:
            guard isRunning else { return }
            controlRequests = []
            hasGrantedControl = false
            state = .prepared
        }
    }

    private func shellQuoted(_ value: String) -> String {
        "'\(value.replacingOccurrences(of: "'", with: "'\\\"'\\\"'"))'"
    }

}

private enum ValidationError: LocalizedError {
    case invalidPort
    case missingRepository
    case missingLANHost
    case preparationFailed
    case roomNotPrepared
    case missingInvite
    case missingGuestName
    case hostNotRunning

    var errorDescription: String? {
        switch self {
        case .invalidPort:
            return String(localized: "astraRoom.error.invalidPort", defaultValue: "Enter a TCP port between 1 and 65535.")
        case .missingRepository:
            return String(localized: "astraRoom.error.missingRepository", defaultValue: "Choose a clean Git repository before preparing the room.")
        case .missingLANHost:
            return String(localized: "astraRoom.error.missingLANHost", defaultValue: "Enter this Mac’s non-loopback LAN address or hostname.")
        case .preparationFailed:
            return String(localized: "astraRoom.error.preparationFailed", defaultValue: "The isolated workspace was not prepared.")
        case .roomNotPrepared:
            return String(localized: "astraRoom.error.roomNotPrepared", defaultValue: "Prepare the room before starting its host.")
        case .missingInvite:
            return String(localized: "astraRoom.error.missingInvite", defaultValue: "Paste an Astra room invite first.")
        case .missingGuestName:
            return String(localized: "astraRoom.error.missingGuestName", defaultValue: "Enter a guest name.")
        case .hostNotRunning:
            return String(localized: "astraRoom.error.hostNotRunning", defaultValue: "Start the host before joining this local room.")
        }
    }
}
