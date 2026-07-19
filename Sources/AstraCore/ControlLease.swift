import Foundation

/// Exclusive permission to send keyboard input to the host terminal.
public struct ControlLease: Codable, Equatable, Sendable {
    /// Participant currently allowed to send input.
    public let participantID: UUID
    /// Instant after which the lease no longer authorizes input.
    public let expiresAt: Date

    /// Creates a control lease.
    public init(participantID: UUID, expiresAt: Date) {
        self.participantID = participantID
        self.expiresAt = expiresAt
    }

    /// Whether this lease remains valid at `date`.
    public func isActive(at date: Date) -> Bool {
        expiresAt > date
    }
}
