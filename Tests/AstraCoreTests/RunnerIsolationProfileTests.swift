import AstraCore
import Testing

@Suite("Runner isolation profile")
struct RunnerIsolationProfileTests {
    @Test("A dedicated runner with no remote passes validation")
    func validProfile() throws {
        let profile = RunnerIsolationProfile(
            runnerUser: "astra-runner",
            workspacePath: "/workspace/project",
            allowedEgressHosts: ["api.openai.com"]
        )

        try profile.validate()
    }

    @Test("A runner cannot retain a Git remote")
    func remoteIsRejected() {
        let profile = RunnerIsolationProfile(
            runnerUser: "astra-runner",
            workspacePath: "/workspace/project",
            allowedEgressHosts: ["api.openai.com"],
            gitRemoteDisabled: false
        )

        #expect(throws: RunnerIsolationError.gitRemoteEnabled) {
            try profile.validate()
        }
    }
}
