import Crypto
import Foundation

/// SHA-256 through swift-crypto (D187: CryptoKit on Apple platforms, BoringSSL on Linux), so every client derives the same number
/// from the same event IDs (the Lucky Wheel's draw, D197); not for secrets.
public enum HaloSHA256 {
    public static func digest(_ message: [UInt8]) -> [UInt8] {
        Array(SHA256.hash(data: Data(message)))
    }
}
