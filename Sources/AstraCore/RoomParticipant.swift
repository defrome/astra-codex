import Foundation

/// A participant joined to a shared terminal room.
public struct RoomParticipant: Codable, Equatable, Sendable, Identifiable {
    /// Stable identity issued by the host for this room.
    public let id: UUID
    /// Human-readable label shown to other room participants.
    public let displayName: String
    /// Authority level in this room.
    public let role: Role

    /// Creates a room participant.
    public init(id: UUID = UUID(), displayName: String, role: Role) {
        self.id = id
        self.displayName = displayName
        self.role = role
    }

    /// The participant's room authority level.
    public enum Role: String, Codable, Equatable, Sendable {
        /// Owns the terminal and can preempt guest control.
        case host
        /// Can observe and request the single input-control lease.
        case guest
    }
}
