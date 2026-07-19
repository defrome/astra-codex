import Foundation

/// A local Git worktree that can import a reviewed patch.
public struct GitRepository: Sendable {
    /// Root directory of the repository.
    public let rootURL: URL

    /// Creates a Git repository helper.
    public init(rootURL: URL) {
        self.rootURL = rootURL.standardizedFileURL
    }

    /// Applies a patch file to the repository worktree.
    public func applyPatch(at patchURL: URL) throws {
        let resolvedPatchURL = patchURL.standardizedFileURL
        guard FileManager.default.fileExists(atPath: resolvedPatchURL.path) else {
            throw GitRepositoryError.missingPatchFile
        }
        try ensureRepository()
        try ensureCleanWorktree()
        _ = try runGit([
            "apply",
            "--index",
            "--binary",
            "--whitespace=nowarn",
            resolvedPatchURL.path,
        ])
    }

    /// Verifies that the helper points at a Git worktree.
    public func ensureRepository() throws {
        do {
            let output = try runGit(["rev-parse", "--is-inside-work-tree"])
            guard output.trimmingCharacters(in: .whitespacesAndNewlines) == "true" else {
                throw GitRepositoryError.notAGitRepository
            }
        } catch {
            throw GitRepositoryError.notAGitRepository
        }
    }

    /// Verifies that the worktree has no staged or unstaged changes.
    public func ensureCleanWorktree() throws {
        let output = try runGit(["status", "--porcelain"])
        guard output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GitRepositoryError.dirtyWorktree
        }
    }

    private func runGit(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.currentDirectoryURL = rootURL
        process.arguments = arguments

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("astra-git-\(UUID().uuidString)")
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        let outputHandle = try FileHandle(forWritingTo: outputURL)
        defer {
            try? outputHandle.close()
            try? FileManager.default.removeItem(at: outputURL)
        }
        process.standardOutput = outputHandle
        process.standardError = outputHandle

        try process.run()
        process.waitUntilExit()

        try outputHandle.close()
        let data = try Data(contentsOf: outputURL)
        let output = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            throw GitRepositoryError.gitCommandFailed(arguments: arguments, output: output)
        }
        return output
    }
}

/// Errors produced while importing a patch into a Git repository.
public enum GitRepositoryError: Error, Equatable, Sendable {
    /// The target path is not a Git worktree.
    case notAGitRepository
    /// The worktree has staged or unstaged changes.
    case dirtyWorktree
    /// The patch file does not exist.
    case missingPatchFile
    /// Git returned a nonzero exit status.
    case gitCommandFailed(arguments: [String], output: String)
}
