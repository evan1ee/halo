import Crypto
import Foundation
import HaloFoundation

/// SHA-256 over canonical JSON (docs/coin/PROTOCOL.md §5, D187). swift-crypto forwards to CryptoKit on Apple platforms and uses
/// BoringSSL on Linux, so every platform produces the same digest. Pure; works on Linux.
public enum CoinHash {
    /// Lowercase hex SHA-256 of `data`.
    public static func sha256Hex(_ data: Data) -> String {
        let digits = Array("0123456789abcdef".utf8)
        var hex: [UInt8] = []
        hex.reserveCapacity(64)
        for byte in SHA256.hash(data: data) {
            hex.append(digits[Int(byte >> 4)])
            hex.append(digits[Int(byte & 0x0F)])
        }
        return String(decoding: hex, as: UTF8.self)
    }

    /// The hash of one Coin event: SHA-256 of the canonical form of
    /// `{"content": <content without m.relates_to>, "ledger": <genesis event ID>, "room", "sender", "type"}`.
    /// `ledger` is nil for the genesis, whose own event ID isn't known when it is written. Event IDs, timestamps and devices are
    /// deliberately not part of it: every reader sees the same values for the fields that are.
    public static func entryHash(type: String, content: [String: CanonicalJSON.Value], sender: UserID, room: RoomID,
                                 ledger: EventID?) -> String {
        var hashed = content
        hashed.removeValue(forKey: CoinProtocol.relationKey)
        var object: [String: CanonicalJSON.Value] = [
            "content": .object(hashed), "room": .string(room.rawValue), "sender": .string(sender.rawValue), "type": .string(type),
        ]
        if let ledger { object["ledger"] = .string(ledger.rawValue) }
        return sha256Hex(CanonicalJSON.encode(.object(object)))
    }

    /// Whether `text` has the shape of an entry hash: 64 lowercase hex characters.
    public static func isHash(_ text: String) -> Bool {
        text.utf8.count == 64 && text.utf8.allSatisfy { (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }
    }
}
