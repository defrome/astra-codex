import AstraCore
import Foundation
import Darwin

@main
struct AstraHostCommand {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        guard let command = arguments.first else {
            fail(usage)
        }

        switch command {
        case "create-room":
            createRoom(arguments: Array(arguments.dropFirst()))
        case "apply-patch":
            applyPatch(arguments: Array(arguments.dropFirst()))
        default:
            fail(usage)
        }
    }

    private static let usage = """
    Usage:
      astra-host create-room --host <LAN-hostname-or-IP> [--port <port>]
      astra-host apply-patch --patch <patch-path> [--repo <repository-path>]
    """

    private static func createRoom(arguments: [String]) {
        guard let hostIndex = arguments.firstIndex(of: "--host"), arguments.indices.contains(hostIndex + 1) else {
            fail("Missing --host. Use a LAN hostname or IP address.")
        }
        let host = arguments[hostIndex + 1]
        let port: UInt16
        if let portIndex = arguments.firstIndex(of: "--port") {
            guard arguments.indices.contains(portIndex + 1),
                  let parsedPort = UInt16(arguments[portIndex + 1]) else {
                fail("Invalid --port. Use a value between 1 and 65535.")
            }
            port = parsedPort
        } else {
            port = 47_431
        }

        do {
            let invite = try RoomInvite(host: host, port: port)
            print(RoomInviteLink().encode(invite))
        } catch let error as RoomInviteError {
            switch error {
            case .invalidHost:
                fail("Invalid --host. Use a non-loopback LAN hostname or IPv4 address.")
            case .invalidPort:
                fail("Invalid --port. Use a value between 1 and 65535.")
            }
        } catch {
            fail("Unable to create room invite: \(error.localizedDescription)")
        }
    }

    private static func applyPatch(arguments: [String]) {
        let fileManager = FileManager.default
        let repositoryPath = value(after: "--repo", in: arguments) ?? fileManager.currentDirectoryPath
        guard let patchPath = value(after: "--patch", in: arguments) else {
            fail("Missing --patch. Provide the review patch exported from astra-runner.")
        }

        let repository = GitRepository(rootURL: URL(fileURLWithPath: repositoryPath))
        do {
            try repository.applyPatch(at: URL(fileURLWithPath: patchPath))
            print("Applied patch \(patchPath) to \(repositoryPath)")
        } catch let error as GitRepositoryError {
            fail("astra-host: \(message(for: error))")
        } catch {
            fail("astra-host: \(error.localizedDescription)")
        }
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }

    private static func message(for error: GitRepositoryError) -> String {
        switch error {
        case .notAGitRepository:
            return "the target path is not a Git worktree"
        case .dirtyWorktree:
            return "the worktree has staged or unstaged changes"
        case .missingPatchFile:
            return "the patch file does not exist"
        case let .gitCommandFailed(arguments, output):
            let command = arguments.joined(separator: " ")
            let trimmedOutput = output.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedOutput.isEmpty {
                return "git \(command) failed"
            }
            return "git \(command) failed: \(trimmedOutput)"
        }
    }

    private static func fail(_ message: String) -> Never {
        fputs("\(message)\n", stderr)
        exit(EXIT_FAILURE)
    }
}
