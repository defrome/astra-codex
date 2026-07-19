import Foundation

/// A LAN connection descriptor for a host-owned shared terminal room.
public struct RoomInvite: Codable, Equatable, Sendable {
    /// Stable identifier of the room.
    public let roomID: UUID
    /// LAN hostname or IP address of the host.
    public let host: String
    /// TLS port exposed by the host.
    public let port: UInt16
    /// Pairing secret supplied by the guest during the initial handshake.
    public let secret: RoomSecret

    /// Creates a room invite for a non-loopback LAN hostname or IPv4 address.
    public init(
        roomID: UUID = UUID(),
        host: String,
        port: UInt16 = 47_431,
        secret: RoomSecret = .generate()
    ) throws {
        let normalizedHost = host.lowercased()
        guard Self.isValidHost(normalizedHost) else {
            throw RoomInviteError.invalidHost
        }
        guard port != 0 else {
            throw RoomInviteError.invalidPort
        }
        self.roomID = roomID
        self.host = normalizedHost
        self.port = port
        self.secret = secret
    }

    /// Decodes and validates an invite received through a trusted handoff.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            roomID: container.decode(UUID.self, forKey: .roomID),
            host: container.decode(String.self, forKey: .host),
            port: container.decode(UInt16.self, forKey: .port),
            secret: container.decode(RoomSecret.self, forKey: .secret)
        )
    }

    /// A value safe for a QR code or a trusted copy-paste handoff.
    public var encodedValue: String {
        let payload = try! JSONEncoder().encode(self)
        return payload.base64EncodedString()
    }

    private enum CodingKeys: String, CodingKey {
        case roomID
        case host
        case port
        case secret
    }

    private static func isValidHost(_ host: String) -> Bool {
        guard !host.isEmpty,
              host.count <= 253,
              host.unicodeScalars.allSatisfy({ scalar in
                  scalar.isASCII && (scalar.properties.isAlphabetic || scalar.properties.numericType != nil || scalar == "-" || scalar == ".")
              }),
              host != "localhost",
              !host.hasSuffix(".localhost") else {
            return false
        }

        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.allSatisfy({ label in
            !label.isEmpty && label.count <= 63 && label.first != "-" && label.last != "-"
        }) else {
            return false
        }

        let octets = labels.compactMap { Int($0) }
        if octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) {
            return octets[0] != 0 && octets[0] != 127
        }
        return true
    }
}

/// Errors produced while validating a room invite.
public enum RoomInviteError: Error, Equatable, Sendable {
    /// The invite target is not a routable LAN hostname or IPv4 address.
    case invalidHost
    /// The invite does not identify a usable TCP port.
    case invalidPort
}
