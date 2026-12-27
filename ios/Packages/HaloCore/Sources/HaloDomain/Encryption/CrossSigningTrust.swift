import Crypto
import Foundation

/// Pure Matrix cross-signing trust evaluator over a `/keys/query` response.
/// Strictly fail-closed: any missing, malformed, failed, or invalid proof yields `.unknown` (when identity/chain cannot
/// be established) or `.unverified` (when a device lacks valid self- and cross-signing signatures). Never guesses `.verified`.
public enum CrossSigningTrust {
    public static func evaluate(
        keysQueryJSON: Data,
        ownUserID: String,
        trustedMasterKey: String,
        deviceIDs: [String]
    ) -> [String: DeviceTrust] {
        let allUnknown = Dictionary(uniqueKeysWithValues: deviceIDs.map { ($0, DeviceTrust.unknown) })
        guard !deviceIDs.isEmpty else { return [:] }

        let normalizedMasterKey = stripEd25519Prefix(trustedMasterKey)
        guard let masterKeyBytes = decodeUnpaddedBase64(normalizedMasterKey),
              let masterPublicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: masterKeyBytes)
        else {
            return allUnknown
        }

        guard let root = (try? JSONDecoder().decode(JSONValue.self, from: keysQueryJSON))?.object else {
            return allUnknown
        }

        // If the server reported a failure for the account's own homeserver, we cannot trust missing device entries.
        if let serverName = serverName(from: ownUserID),
           let failures = root["failures"]?.object,
           failures[serverName] != nil {
            return allUnknown
        }

        guard let selfSigningObject = root["self_signing_keys"]?.object?[ownUserID]?.object,
              selfSigningObject["user_id"]?.string == ownUserID,
              selfSigningObject["usage"]?.array?.contains(where: { $0.string == "self_signing" }) == true,
              let sskKeys = selfSigningObject["keys"]?.object,
              let (sskKeyID, sskPublicKey) = firstEd25519Key(in: sskKeys)
        else {
            return allUnknown
        }

        let masterKeyID = "ed25519:\(normalizedMasterKey)"
        guard verifySignature(
            in: selfSigningObject,
            signer: ownUserID,
            keyID: masterKeyID,
            publicKey: masterPublicKey
        ) else {
            return allUnknown
        }

        guard let deviceKeysRoot = root["device_keys"]?.object else {
            return allUnknown
        }
        let ownDevices = deviceKeysRoot[ownUserID]?.object ?? [:]

        var result: [String: DeviceTrust] = [:]
        result.reserveCapacity(deviceIDs.count)
        for deviceID in deviceIDs {
            guard let deviceObject = ownDevices[deviceID]?.object else {
                // Valid `/keys/query` with no device keys uploaded for this session means it has no verified E2EE identity.
                result[deviceID] = .unverified
                continue
            }
            guard deviceObject["user_id"]?.string == ownUserID,
                  deviceObject["device_id"]?.string == deviceID,
                  let keys = deviceObject["keys"]?.object,
                  let deviceKeyBase64 = keys["ed25519:\(deviceID)"]?.string,
                  let deviceKeyBytes = decodeUnpaddedBase64(deviceKeyBase64),
                  let devicePublicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: deviceKeyBytes)
            else {
                result[deviceID] = .unverified
                continue
            }

            let canonical = canonicalSignedBytes(deviceObject)
            let hasSelfSignature = verifySignature(
                in: deviceObject,
                canonicalBytes: canonical,
                signer: ownUserID,
                keyID: "ed25519:\(deviceID)",
                publicKey: devicePublicKey
            )
            let hasCrossSignature = verifySignature(
                in: deviceObject,
                canonicalBytes: canonical,
                signer: ownUserID,
                keyID: sskKeyID,
                publicKey: sskPublicKey
            )
            result[deviceID] = (hasSelfSignature && hasCrossSignature) ? .verified : .unverified
        }
        return result
    }

    // MARK: - Key & Signature Helpers

    private static func stripEd25519Prefix(_ key: String) -> String {
        let prefix = "ed25519:"
        return key.hasPrefix(prefix) ? String(key.dropFirst(prefix.count)) : key
    }

    private static func serverName(from userID: String) -> String? {
        guard let colon = userID.firstIndex(of: ":") else { return nil }
        let name = userID[userID.index(after: colon)...]
        return name.isEmpty ? nil : String(name)
    }

    private static func firstEd25519Key(in keys: [String: JSONValue]) -> (String, Curve25519.Signing.PublicKey)? {
        for keyID in keys.keys.sorted() where keyID.hasPrefix("ed25519:") {
            guard let base64 = keys[keyID]?.string,
                  let bytes = decodeUnpaddedBase64(base64),
                  let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: bytes)
            else { continue }
            return (keyID, publicKey)
        }
        return nil
    }

    private static func verifySignature(
        in object: [String: JSONValue],
        canonicalBytes: Data? = nil,
        signer: String,
        keyID: String,
        publicKey: Curve25519.Signing.PublicKey
    ) -> Bool {
        guard let signatureBase64 = object["signatures"]?.object?[signer]?.object?[keyID]?.string,
              let signatureBytes = decodeUnpaddedBase64(signatureBase64)
        else { return false }
        let payload = canonicalBytes ?? canonicalSignedBytes(object)
        return publicKey.isValidSignature(signatureBytes, for: payload)
    }

    static func decodeUnpaddedBase64(_ text: String) -> Data? {
        guard !text.isEmpty, text.count % 4 != 1 else { return nil }
        let allowed = text.utf8.allSatisfy { byte in
            (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte) || (0x30...0x39).contains(byte)
                || byte == UInt8(ascii: "+") || byte == UInt8(ascii: "/")
        }
        guard allowed else { return nil }
        let remainder = text.count % 4
        let padded = remainder == 0 ? text : text + String(repeating: "=", count: 4 - remainder)
        return Data(base64Encoded: padded)
    }

    // MARK: - Matrix Canonical JSON

    private static func canonicalSignedBytes(_ object: [String: JSONValue]) -> Data {
        var stripped = object
        stripped.removeValue(forKey: "signatures")
        stripped.removeValue(forKey: "unsigned")
        var bytes: [UInt8] = []
        write(.object(stripped), into: &bytes)
        return Data(bytes)
    }

    private static let hexDigits = Array("0123456789abcdef".utf8)

    private static func write(_ value: JSONValue, into bytes: inout [UInt8]) {
        switch value {
        case .null:
            bytes += Array("null".utf8)
        case .bool(let flag):
            bytes += Array((flag ? "true" : "false").utf8)
        case .int(let number):
            bytes += Array(String(number).utf8)
        case .double(let number):
            if number.isFinite {
                bytes += Array(String(number).utf8)
            } else {
                bytes += Array("null".utf8)
            }
        case .string(let text):
            writeString(text, into: &bytes)
        case .array(let items):
            bytes.append(UInt8(ascii: "["))
            for (index, item) in items.enumerated() {
                if index > 0 { bytes.append(UInt8(ascii: ",")) }
                write(item, into: &bytes)
            }
            bytes.append(UInt8(ascii: "]"))
        case .object(let members):
            bytes.append(UInt8(ascii: "{"))
            let keys = members.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
            for (index, key) in keys.enumerated() {
                if index > 0 { bytes.append(UInt8(ascii: ",")) }
                writeString(key, into: &bytes)
                bytes.append(UInt8(ascii: ":"))
                if let member = members[key] { write(member, into: &bytes) }
            }
            bytes.append(UInt8(ascii: "}"))
        }
    }

    private static func writeString(_ text: String, into bytes: inout [UInt8]) {
        bytes.append(UInt8(ascii: "\""))
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x22: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "\"")]
            case 0x5C: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "\\")]
            case 0x08: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "b")]
            case 0x09: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "t")]
            case 0x0A: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "n")]
            case 0x0C: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "f")]
            case 0x0D: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "r")]
            case 0x00..<0x20:
                let code = Int(scalar.value)
                bytes += Array("\\u00".utf8) + [hexDigits[code >> 4], hexDigits[code & 0xF]]
            default:
                bytes += Array(String(scalar).utf8)
            }
        }
        bytes.append(UInt8(ascii: "\""))
    }

    private enum JSONValue: Decodable, Sendable {
        case null
        case bool(Bool)
        case int(Int64)
        case double(Double)
        case string(String)
        case array([JSONValue])
        case object([String: JSONValue])

        var string: String? { if case .string(let value) = self { value } else { nil } }
        var array: [JSONValue]? { if case .array(let value) = self { value } else { nil } }
        var object: [String: JSONValue]? { if case .object(let value) = self { value } else { nil } }

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                self = .null
            } else if let bool = try? container.decode(Bool.self) {
                self = .bool(bool)
            } else if let int = try? container.decode(Int64.self) {
                self = .int(int)
            } else if let double = try? container.decode(Double.self) {
                self = .double(double)
            } else if let string = try? container.decode(String.self) {
                self = .string(string)
            } else if let array = try? container.decode([JSONValue].self) {
                self = .array(array)
            } else {
                self = .object(try container.decode([String: JSONValue].self))
            }
        }
    }
}
