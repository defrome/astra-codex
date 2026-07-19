import AstraCore
import Testing

@Suite("Runner security policy")
struct RunnerSecurityTests {
    @Test("Runner profile requires host home and Keychain denial")
    func profileDeniesHostSecrets() {
        let profile = RunnerIsolationProfile(
            runnerUser: "astra-runner",
            workspacePath: "/workspace/project",
            deniedHostPaths: ["/Users"],
            allowedEgressHosts: ["api.openai.com"]
        )

        #expect(throws: RunnerIsolationError.hostSecretPathNotDenied) {
            try profile.validate()
        }
    }

    @Test("Runner profile requires an explicit egress allowlist")
    func profileRejectsOpenEgress() {
        let profile = RunnerIsolationProfile(
            runnerUser: "astra-runner",
            workspacePath: "/workspace/project",
            allowedEgressHosts: []
        )

        #expect(throws: RunnerIsolationError.noCodexEgress) {
            try profile.validate()
        }
    }
}
