import AstraCore
import Foundation
import Testing

@Suite("Git patch import")
struct GitRepositoryTests {
    @Test("A reviewed patch applies to a clean repository")
    func applyPatchToCleanRepository() throws {
        let fixture = try makeRepositoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootDirectory) }

        try "updated\n".write(to: fixture.fileURL, atomically: true, encoding: .utf8)
        let patchURL = fixture.rootDirectory.appendingPathComponent("review.patch")
        let patch = try runGit(["diff", "--binary", "HEAD"], in: fixture.repositoryURL)
        try patch.write(to: patchURL, atomically: true, encoding: .utf8)
        try runGit(["checkout", "--", "notes.txt"], in: fixture.repositoryURL)

        let repository = GitRepository(rootURL: fixture.repositoryURL)
        try repository.applyPatch(at: patchURL)

        let content = try String(contentsOf: fixture.fileURL, encoding: .utf8)
        #expect(content == "updated\n")
    }

    @Test("A dirty worktree is rejected before patch import")
    func dirtyWorktreeIsRejected() throws {
        let fixture = try makeRepositoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootDirectory) }

        let patchURL = fixture.rootDirectory.appendingPathComponent("review.patch")
        try "placeholder\n".write(to: patchURL, atomically: true, encoding: .utf8)
        try "dirty\n".write(to: fixture.fileURL, atomically: true, encoding: .utf8)

        let repository = GitRepository(rootURL: fixture.repositoryURL)
        #expect(throws: GitRepositoryError.dirtyWorktree) {
            try repository.applyPatch(at: patchURL)
        }
    }

    @Test("A non-repository path is rejected")
    func nonRepositoryPathIsRejected() throws {
        let rootDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("astra-git-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }

        let patchURL = rootDirectory.appendingPathComponent("review.patch")
        try "placeholder\n".write(to: patchURL, atomically: true, encoding: .utf8)

        let repository = GitRepository(rootURL: rootDirectory)
        #expect(throws: GitRepositoryError.notAGitRepository) {
            try repository.applyPatch(at: patchURL)
        }
    }

    @Test("A missing patch file is rejected")
    func missingPatchFileIsRejected() throws {
        let fixture = try makeRepositoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.rootDirectory) }

        let missingPatchURL = fixture.rootDirectory.appendingPathComponent("missing.patch")
        let repository = GitRepository(rootURL: fixture.repositoryURL)

        #expect(throws: GitRepositoryError.missingPatchFile) {
            try repository.applyPatch(at: missingPatchURL)
        }
    }

    private struct Fixture {
        let rootDirectory: URL
        let repositoryURL: URL
        let fileURL: URL
    }

    private func makeRepositoryFixture() throws -> Fixture {
        let rootDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("astra-git-\(UUID().uuidString)", isDirectory: true)
        let repositoryURL = rootDirectory.appendingPathComponent("repo", isDirectory: true)
        try FileManager.default.createDirectory(at: repositoryURL, withIntermediateDirectories: true)

        try runGit(["init"], in: repositoryURL)
        try runGit(["config", "user.name", "Astra Test"], in: repositoryURL)
        try runGit(["config", "user.email", "test@example.com"], in: repositoryURL)

        let fileURL = repositoryURL.appendingPathComponent("notes.txt")
        try "original\n".write(to: fileURL, atomically: true, encoding: .utf8)
        try runGit(["add", "notes.txt"], in: repositoryURL)
        try runGit(["commit", "-m", "base"], in: repositoryURL)

        return Fixture(rootDirectory: rootDirectory, repositoryURL: repositoryURL, fileURL: fileURL)
    }

    @discardableResult
    private func runGit(_ arguments: [String], in directory: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.currentDirectoryURL = directory
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(decoding: data, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            throw GitRepositoryError.gitCommandFailed(arguments: arguments, output: output)
        }
        return output
    }
}
