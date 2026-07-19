import Foundation

/// Runs and owns the local processes that back an Astra room.
actor AstraRoomProcessService {
    enum Error: LocalizedError {
        case commandFailed(AstraRoomCommandResult)
        case roomAlreadyRunning

        var errorDescription: String? {
            switch self {
            case let .commandFailed(result):
                let message = result.standardError.trimmingCharacters(in: .whitespacesAndNewlines)
                return message.isEmpty
                    ? String(localized: "astraRoom.error.commandFailed", defaultValue: "The Astra room command failed.")
                    : message
            case .roomAlreadyRunning:
                return String(localized: "astraRoom.error.roomAlreadyRunning", defaultValue: "This Astra room is already running.")
            }
        }
    }

    private var hostProcess: Process?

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

    func startHost(roomID: String, invite: String, certificate: URL, key: URL, in projectRoot: URL) throws {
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
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        hostProcess = process
    }

    func stopHost() {
        hostProcess?.interrupt()
        hostProcess = nil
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
