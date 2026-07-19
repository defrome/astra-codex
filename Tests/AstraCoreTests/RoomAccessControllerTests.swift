import AstraCore
import Foundation
import Testing

@Suite("Room access controller")
struct RoomAccessControllerTests {
    @Test("A valid guest can claim the only control lease")
    func validGuestClaimsControl() async throws {
        let secret = try RoomSecret(base64Value: "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=")
        let invite = try RoomInvite(host: "host.local", secret: secret)
        let host = RoomParticipant(displayName: "Owner", role: .host)
        let controller = RoomAccessController(invite: invite, host: host)
        let guest = try await controller.join(displayName: "Worker", presentedSecret: secret)
        let now = Date(timeIntervalSince1970: 1_000)

        let lease = try await controller.claimControl(participantID: guest.id, now: now)
        try await controller.authorizeInput(from: guest.id, now: now)

        #expect(lease.participantID == guest.id)
    }

    @Test("A second guest cannot type while another guest controls the terminal")
    func controlLeaseIsExclusive() async throws {
        let secret = try RoomSecret(base64Value: "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=")
        let invite = try RoomInvite(host: "host.local", secret: secret)
        let host = RoomParticipant(displayName: "Owner", role: .host)
        let controller = RoomAccessController(invite: invite, host: host)
        let firstGuest = try await controller.join(displayName: "First", presentedSecret: secret)
        let secondGuest = try await controller.join(displayName: "Second", presentedSecret: secret)
        let now = Date(timeIntervalSince1970: 1_000)

        _ = try await controller.claimControl(participantID: firstGuest.id, now: now)

        await #expect(throws: RoomAccessError.controlHeld) {
            try await controller.claimControl(participantID: secondGuest.id, now: now)
        }
        await #expect(throws: RoomAccessError.controlRequired) {
            try await controller.authorizeInput(from: secondGuest.id, now: now)
        }
    }

    @Test("The host can preempt a guest control lease")
    func hostPreemptsGuest() async throws {
        let secret = try RoomSecret(base64Value: "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=")
        let invite = try RoomInvite(host: "host.local", secret: secret)
        let host = RoomParticipant(displayName: "Owner", role: .host)
        let controller = RoomAccessController(invite: invite, host: host)
        let guest = try await controller.join(displayName: "Worker", presentedSecret: secret)
        let now = Date(timeIntervalSince1970: 1_000)

        _ = try await controller.claimControl(participantID: guest.id, now: now)
        let hostLease = try await controller.claimControl(participantID: host.id, now: now)

        #expect(hostLease.participantID == host.id)
    }

    @Test("Invalid invite secrets cannot join the room")
    func invalidSecretCannotJoin() async throws {
        let secret = try RoomSecret(base64Value: "MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=")
        let differentSecret = try RoomSecret(base64Value: "ZmVkY2JhOTg3NjU0MzIxMGZlZGNiYTk4NzY1NDMyMTA=")
        let invite = try RoomInvite(host: "host.local", secret: secret)
        let controller = RoomAccessController(
            invite: invite,
            host: RoomParticipant(displayName: "Owner", role: .host)
        )

        await #expect(throws: RoomAccessError.invalidInvite) {
            try await controller.join(displayName: "Intruder", presentedSecret: differentSecret)
        }
    }
}
