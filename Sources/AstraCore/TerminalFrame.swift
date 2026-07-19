import Foundation

/// Wire values exchanged between a host terminal and a guest client.
public enum TerminalFrame: Codable, Equatable, Sendable {
    /// Complete terminal screen used after joining or recovering from a gap.
    case screenSnapshot(sequence: UInt64, columns: UInt16, rows: UInt16, contents: Data)
    /// Incremental terminal renderer update following a screen snapshot.
    case screenDiff(sequence: UInt64, contents: Data)
    /// Keyboard bytes accepted only after host-side lease authorization.
    case input(sequence: UInt64, bytes: Data)
    /// Host-notified controller change; it never resizes the host PTY.
    case controllerChanged(participantID: UUID?)
}
