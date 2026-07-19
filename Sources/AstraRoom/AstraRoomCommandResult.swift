import Foundation

/// Captures the output and exit status of an Astra room command.
struct AstraRoomCommandResult: Sendable {
    let standardOutput: String
    let standardError: String
    let exitStatus: Int32
}
