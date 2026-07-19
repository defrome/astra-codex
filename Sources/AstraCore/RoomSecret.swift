import CryptoKit
import Foundation

/// A 256-bit secret embedded in a one-time LAN room invite.
public struct RoomSecret: Codable, Equatable, Sendable {
    /// The Base64 representation transferred only through a trusted invite channel.
    public let base64Value: String

    /// Creates a validated secret from an invite payload.
    public init(base64Value: String) throws {
        guard let data = Data(base64Encoded: base64Value), data.count == 32 else {
            throw RoomSecretError.invalidEncoding
        }
        self.base64Value = base64Value
    }

    /// Creates a fresh cryptographically secure room secret.
    public static func generate() -> RoomSecret {
        var generator = SystemRandomNumberGenerator()
        let bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return try! RoomSecret(base64Value: Data(bytes).base64EncodedString())
    }

    /// A non-reversible identifier used by the host to validate join attempts.
    public var commitment: String {
        SHA256.hash(data: Data(base64Value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Returns whether a presented invite secret matches this secret.
    public func matches(_ presented: RoomSecret) -> Bool {
        let expected = Data(base64Value.utf8)
        let actual = Data(presented.base64Value.utf8)
        return expected.withUnsafeBytes { expectedBytes in
            actual.withUnsafeBytes { actualBytes in
                safeCompare(expectedBytes, actualBytes)
            }
        }
    }

    private func safeCompare(_ lhs: UnsafeRawBufferPointer, _ rhs: UnsafeRawBufferPointer) -> Bool {
        guard lhs.count == rhs.count else { return false }
        var difference: UInt8 = 0
        for index in lhs.indices {
            difference |= lhs[index] ^ rhs[index]
        }
        return difference == 0
    }
}

/// Errors produced while decoding a room secret.
public enum RoomSecretError: Error, Equatable, Sendable {
    /// The invite did not contain exactly 256 bits of Base64 data.
    case invalidEncoding
}
