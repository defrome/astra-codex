import Foundation

/// Immutable configuration required before a full-control terminal room can start.
public struct RunnerIsolationProfile: Codable, Equatable, Sendable {
    /// Unprivileged account that owns the isolated Codex process.
    public let runnerUser: String
    /// Directory containing the staged, room-specific working copy.
    public let workspacePath: String
    /// Host paths that must never be mounted or exposed to the runner.
    public let deniedHostPaths: [String]
    /// The only network hosts the runner may reach.
    public let allowedEgressHosts: [String]
    /// Whether the staged clone has had all Git remotes removed.
    public let gitRemoteDisabled: Bool

    /// Creates a runner profile.
    public init(
        runnerUser: String,
        workspacePath: String,
        deniedHostPaths: [String] = ["/Users", "/private/var/db", "/Library/Keychains"],
        allowedEgressHosts: [String],
        gitRemoteDisabled: Bool = true
    ) {
        self.runnerUser = runnerUser
        self.workspacePath = workspacePath
        self.deniedHostPaths = deniedHostPaths
        self.allowedEgressHosts = allowedEgressHosts
        self.gitRemoteDisabled = gitRemoteDisabled
    }

    /// Rejects profiles that cannot uphold the host-secret boundary.
    public func validate() throws {
        guard !runnerUser.isEmpty, !workspacePath.isEmpty else {
            throw RunnerIsolationError.missingRunnerIdentity
        }
        guard gitRemoteDisabled else {
            throw RunnerIsolationError.gitRemoteEnabled
        }
        guard deniedHostPaths.contains("/Users"), deniedHostPaths.contains("/Library/Keychains") else {
            throw RunnerIsolationError.hostSecretPathNotDenied
        }
        guard !allowedEgressHosts.isEmpty else {
            throw RunnerIsolationError.noCodexEgress
        }
    }
}

/// Errors produced by an unsafe runner profile.
public enum RunnerIsolationError: Error, Equatable, Sendable {
    /// The runner user or working copy path is absent.
    case missingRunnerIdentity
    /// The working copy retains a Git remote.
    case gitRemoteEnabled
    /// The profile does not deny the host home or Keychain paths.
    case hostSecretPathNotDenied
    /// Codex could not reach any explicitly allowed endpoint.
    case noCodexEgress
}
