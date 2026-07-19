import AstraCore
import Foundation
import Testing

@Suite("Room invite links")
struct RoomInviteLinkTests {
    @Test("A LAN invite link round-trips its connection details")
    func roundTripsInvite() throws {
        let secret = try RoomSecret(base64Value: "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=")
        let invite = try RoomInvite(
            roomID: UUID(uuidString: "3D7AC7CF-D509-4EDC-98E8-D50D910F1CD7")!,
            host: "Studio-Mac.Local",
            port: 47_431,
            secret: secret
        )

        let encoded = RoomInviteLink().encode(invite)
        let decoded = try RoomInviteLink().decode(encoded)

        #expect(decoded == invite)
        #expect(encoded.hasPrefix("astra://join?v=1&"))
        #expect(!encoded.contains("token"))
    }

    @Test(arguments: ["localhost", "worker.localhost", "127.0.0.1", "0.0.0.0", "bad host", "-host.local"])
    func rejectsNonLANHosts(host: String) {
        #expect(throws: RoomInviteError.invalidHost) {
            try RoomInvite(host: host)
        }
    }

    @Test("A malformed or ambiguous link is rejected")
    func rejectsMalformedLink() throws {
        let secret = try RoomSecret(base64Value: "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=")
        let invite = try RoomInvite(host: "host.local", secret: secret)
        let encoded = RoomInviteLink().encode(invite)
        let ambiguous = encoded + "&h=other.local"

        #expect(throws: RoomInviteLinkError.invalidLink) {
            try RoomInviteLink().decode(ambiguous)
        }
    }
}
