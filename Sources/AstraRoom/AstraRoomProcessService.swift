import Foundation

/// Runs and owns the local processes that back an Astra room.
actor AstraRoomProcessService {
    enum HostEvent: Sendable {
        case ready
        case controlRequest(id: String, name: String)
        case controlGranted
        case controlRevoked
        case stopped
    }
    enum Error: LocalizedError {
        case commandFailed(AstraRoomCommandResult)
        case roomAlreadyRunning
        case hostFailedToStart

        var errorDescription: String? {
            switch self {
            case let .commandFailed(result):
                let message = result.standardError.trimmingCharacters(in: .whitespacesAndNewlines)
                return message.isEmpty
                    ? String(localized: "astraRoom.error.commandFailed", defaultValue: "The Astra room command failed.")
                    : message
            case .roomAlreadyRunning:
                return String(localized: "astraRoom.error.roomAlreadyRunning", defaultValue: "This Astra room is already running.")
            case .hostFailedToStart:
                return String(localized: "astraRoom.error.hostFailedToStart", defaultValue: "The Astra room host stopped before it was ready.")
            }
        }
    }

    private var hostProcess: Process?
    private var hostInput: FileHandle?
    private var hostEventContinuation: AsyncStream<HostEvent>.Continuation?
    private var hostStartContinuation: CheckedContinuation<Void, any Swift.Error>?

    func hostEvents() -> AsyncStream<HostEvent> {
        AsyncStream { continuation in
            hostEventContinuation = continuation
        }
    }

    func execute(executable: String, arguments: [String], in projectRoot: URL) async throws -> AstraRoomCommandResult {
        let result = try await run(executable: executable, arguments: arguments, in: projectRoot)
        guard result.exitStatus == 0 else { throw Error.commandFailed(result) }
        return result
    }

    func buildRuntime(in projectRoot: URL) async throws {
        _ = try await execute(
            executable: "/bin/bash",
            arguments: [projectRoot.appendingPathComponent("scripts/astra-runner").path, "build-images"],
            in: projectRoot
        )
    }

    func prepareCertificate(roomID: String, in projectRoot: URL) async throws -> (certificate: URL, key: URL) {
        let roomsDirectory = projectRoot.appendingPathComponent("Runtime/rooms", isDirectory: true)
        try FileManager.default.createDirectory(at: roomsDirectory, withIntermediateDirectories: true)
        let certificate = roomsDirectory.appendingPathComponent("\(roomID).crt")
        let key = roomsDirectory.appendingPathComponent("\(roomID).key")
        _ = try await execute(
            executable: "/usr/bin/openssl",
            arguments: [
                "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", "1",
                "-subj", "/CN=astra-room-\(roomID)",
                "-keyout", key.path,
                "-out", certificate.path,
            ],
            in: projectRoot
        )
        return (certificate, key)
    }

    func startHost(roomID: String, invite: String, certificate: URL, key: URL, in projectRoot: URL) async throws {
        guard hostProcess == nil else { throw Error.roomAlreadyRunning }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = [
            "python3", projectRoot.appendingPathComponent("scripts/astra-lan").path,
            "serve", "--room", roomID,
            "--invite", invite,
            "--certificate", certificate.path,
            "--key", key.path,
            "--", "codex",
        ]
        process.currentDirectoryURL = projectRoot
        let output = Pipe()
        let input = Pipe()
        process.standardOutput = output
        process.standardError = output
        process.standardInput = input
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            Task { await self?.consumeHostOutput(data) }
        }
        process.terminationHandler = { [weak self] _ in
            output.fileHandleForReading.readabilityHandler = nil
            Task { await self?.hostDidStop() }
        }
        try await withCheckedThrowingContinuation { continuation in
            hostStartContinuation = continuation
            do {
                try process.run()
                hostProcess = process
                hostInput = input.fileHandleForWriting
            } catch {
                hostStartContinuation = nil
                continuation.resume(throwing: error)
            }
        }
    }

    func stopHost() {
        hostProcess?.interrupt()
        hostProcess = nil
        try? hostInput?.close()
        hostInput = nil
    }

    func grantControl(to participantID: String) throws {
        try sendHostControlCommand("grant \(participantID)")
    }

    func revokeControl() throws {
        try sendHostControlCommand("revoke")
    }

    private func sendHostControlCommand(_ command: String) throws {
        guard let hostInput else { throw Error.roomAlreadyRunning }
        try hostInput.write(contentsOf: Data("\(command)\n".utf8))
    }

    private func consumeHostOutput(_ data: Data) {
        guard let output = String(data: data, encoding: .utf8) else { return }
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard let marker = fields.first else { continue }
            switch marker {
            case "ASTRA_READY":
                hostStartContinuation?.resume()
                hostStartContinuation = nil
                hostEventContinuation?.yield(.ready)
            case "ASTRA_CONTROL_GRANTED": hostEventContinuation?.yield(.controlGranted)
            case "ASTRA_CONTROL_REVOKED": hostEventContinuation?.yield(.controlRevoked)
            case "ASTRA_CONTROL_REQUEST":
                guard fields.count == 3,
                      let nameData = Data(base64Encoded: String(fields[2])),
                      let name = String(data: nameData, encoding: .utf8) else { continue }
                hostEventContinuation?.yield(.controlRequest(id: String(fields[1]), name: name))
            default: continue
            }
        }
    }

    private func hostDidStop() {
        hostStartContinuation?.resume(throwing: Error.hostFailedToStart)
        hostStartContinuation = nil
        hostProcess = nil
        hostInput = nil
        hostEventContinuation?.yield(.stopped)
    }

    func openGuestTerminal(command: String, roomID: String, in projectRoot: URL) async throws {
        let launcherURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("astra-\(roomID)-\(UUID().uuidString).command")
        let launcher = """
        #!/bin/bash
        trap 'rm -f "$0"' EXIT
        \(command)
        """
        try Data(launcher.utf8).write(to: launcherURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: launcherURL.path)
        _ = try await execute(
            executable: "/usr/bin/open",
            arguments: ["-a", "Terminal", launcherURL.path],
            in: projectRoot
        )
    }

    private func run(executable: String, arguments: [String], in projectRoot: URL) async throws -> AstraRoomCommandResult {
        let process = Process()
        let captureDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("astra-command-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: captureDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: captureDirectory) }
        let outputURL = captureDirectory.appendingPathComponent("stdout")
        let errorURL = captureDirectory.appendingPathComponent("stderr")
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        FileManager.default.createFile(atPath: errorURL.path, contents: nil)
        let output = try FileHandle(forWritingTo: outputURL)
        let error = try FileHandle(forWritingTo: errorURL)
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = projectRoot
        process.standardOutput = output
        process.standardError = error
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Swift.Error>) in
            process.terminationHandler = { _ in continuation.resume() }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
        try? output.close()
        try? error.close()
        let standardOutput = String(data: try Data(contentsOf: outputURL), encoding: .utf8) ?? ""
        let standardError = String(data: try Data(contentsOf: errorURL), encoding: .utf8) ?? ""
        return AstraRoomCommandResult(
            standardOutput: standardOutput,
            standardError: standardError,
            exitStatus: process.terminationStatus
        )
    }
}
