import Foundation

/// Encodes a room invite as a compact, versioned URL for trusted LAN handoff.
public struct RoomInviteLink: Sendable {
    /// Current URL grammar version.
    public static let version = 1

    /// Creates an invite-link codec.
    public init() {}

    /// Encodes an invite without adding account, identity, or cloud-authentication data.
    public func encode(_ invite: RoomInvite) -> String {
        var components = URLComponents()
        components.scheme = "astra"
        components.host = "join"
        components.queryItems = [
            URLQueryItem(name: "v", value: String(Self.version)),
            URLQueryItem(name: "h", value: invite.host),
            URLQueryItem(name: "p", value: String(invite.port)),
            URLQueryItem(name: "r", value: invite.roomID.uuidString),
            URLQueryItem(name: "s", value: invite.secret.base64Value),
        ]
        return components.string!
    }

    /// Decodes and validates an invite link before the guest opens a connection.
    public func decode(_ encodedValue: String) throws -> RoomInvite {
        guard let components = URLComponents(string: encodedValue),
              components.scheme?.lowercased() == "astra",
              components.host?.lowercased() == "join" else {
            throw RoomInviteLinkError.invalidLink
        }
        let values = try values(from: components)
        guard values["v"] == String(Self.version),
              let host = values["h"],
              let portText = values["p"],
              let port = UInt16(portText),
              let roomIDText = values["r"],
              let roomID = UUID(uuidString: roomIDText),
              let secretText = values["s"] else {
            throw RoomInviteLinkError.invalidLink
        }
        do {
            return try RoomInvite(
                roomID: roomID,
                host: host,
                port: port,
                secret: try RoomSecret(base64Value: secretText)
            )
        } catch let error as RoomInviteError {
            throw RoomInviteLinkError.invalidInvite(error)
        } catch let error as RoomSecretError {
            throw RoomInviteLinkError.invalidSecret(error)
        }
    }

    private func values(from components: URLComponents) throws -> [String: String] {
        let permittedNames: Set<String> = ["v", "h", "p", "r", "s"]
        let items = components.queryItems ?? []
        guard items.count == permittedNames.count,
              items.allSatisfy({ permittedNames.contains($0.name) && $0.value != nil }) else {
            throw RoomInviteLinkError.invalidLink
        }

        var values: [String: String] = [:]
        for item in items {
            guard let value = item.value, values[item.name] == nil else {
                throw RoomInviteLinkError.invalidLink
            }
            values[item.name] = value
        }
        return values
    }
}

/// Errors produced while decoding a room invite link.
public enum RoomInviteLinkError: Error, Equatable, Sendable {
    /// The URL does not match the Astra invite-link grammar.
    case invalidLink
    /// The link contains an invalid room target.
    case invalidInvite(RoomInviteError)
    /// The link contains an invalid pairing secret.
    case invalidSecret(RoomSecretError)
}
