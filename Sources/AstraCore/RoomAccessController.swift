import Foundation

/// Host-authoritative admission and single-controller policy for one room.
public actor RoomAccessController {
    private let invite: RoomInvite
    private var participants: [UUID: RoomParticipant]
    private var lease: ControlLease?

    /// Creates a room controller with its host participant already joined.
    public init(invite: RoomInvite, host: RoomParticipant) {
        precondition(host.role == .host)
        self.invite = invite
        self.participants = [host.id: host]
    }

    /// Validates the invite secret and joins a guest to this room.
    public func join(displayName: String, presentedSecret: RoomSecret) throws -> RoomParticipant {
        guard invite.secret.matches(presentedSecret) else {
            throw RoomAccessError.invalidInvite
        }
        let participant = RoomParticipant(displayName: displayName, role: .guest)
        participants[participant.id] = participant
        return participant
    }

    /// Returns all currently joined participants.
    public func joinedParticipants() -> [RoomParticipant] {
        participants.values.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    /// Grants the caller exclusive terminal input for `duration` seconds.
    public func claimControl(
        participantID: UUID,
        duration: TimeInterval = 60,
        now: Date = Date()
    ) throws -> ControlLease {
        guard duration > 0, let participant = participants[participantID] else {
            throw RoomAccessError.unknownParticipant
        }
        if participant.role != .host,
           let activeLease = activeLease(at: now),
           activeLease.participantID != participantID {
            throw RoomAccessError.controlHeld
        }
        let granted = ControlLease(participantID: participantID, expiresAt: now.addingTimeInterval(duration))
        lease = granted
        return granted
    }

    /// Revokes terminal control. Only the host can revoke another participant.
    public func revokeControl(requestedBy participantID: UUID, now: Date = Date()) throws {
        guard let participant = participants[participantID] else {
            throw RoomAccessError.unknownParticipant
        }
        guard participant.role == .host || activeLease(at: now)?.participantID == participantID else {
            throw RoomAccessError.controlRequired
        }
        lease = nil
    }

    /// Ensures that a participant may submit a terminal input event.
    public func authorizeInput(from participantID: UUID, now: Date = Date()) throws {
        guard participants[participantID] != nil else {
            throw RoomAccessError.unknownParticipant
        }
        guard activeLease(at: now)?.participantID == participantID else {
            throw RoomAccessError.controlRequired
        }
    }

    /// Returns the active lease after discarding an expired one.
    public func currentLease(now: Date = Date()) -> ControlLease? {
        activeLease(at: now)
    }

    private func activeLease(at date: Date) -> ControlLease? {
        guard let lease else { return nil }
        guard lease.isActive(at: date) else {
            self.lease = nil
            return nil
        }
        return lease
    }
}

/// Errors returned by the host room authorization policy.
public enum RoomAccessError: Error, Equatable, Sendable {
    /// The guest's invite secret does not match the room.
    case invalidInvite
    /// The participant is not currently joined to this room.
    case unknownParticipant
    /// Another guest currently owns the unexpired control lease.
    case controlHeld
    /// The participant attempted terminal input without the active lease.
    case controlRequired
}
