import Foundation

/// Resolves the checked-out Astra Codex project that owns the isolated room scripts.
struct AstraRoomProjectLocator {
    enum Error: LocalizedError {
        case unavailable

        var errorDescription: String? {
            String(localized: "astraRoom.error.projectUnavailable", defaultValue: "Astra Codex project scripts are unavailable. Launch the app from its project checkout or set ASTRA_PROJECT_ROOT.")
        }
    }

    func locate() throws -> URL {
        var candidates: [URL] = []
        if let configuredPath = ProcessInfo.processInfo.environment["ASTRA_PROJECT_ROOT"], !configuredPath.isEmpty {
            candidates.append(URL(fileURLWithPath: configuredPath, isDirectory: true))
        }
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true))
        candidates.append(URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent())

        for candidate in candidates {
            var current = candidate.standardizedFileURL
            for _ in 0..<8 {
                if FileManager.default.isExecutableFile(atPath: current.appendingPathComponent("scripts/astra-runner").path),
                   FileManager.default.fileExists(atPath: current.appendingPathComponent("scripts/astra-lan").path) {
                    return current
                }
                let parent = current.deletingLastPathComponent()
                guard parent != current else { break }
                current = parent
            }
        }
        throw Error.unavailable
    }
}
