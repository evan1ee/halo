import Crypto
import Foundation
import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("CrossSigningTrust & SessionDevice validation")
struct CrossSigningTrustTests {
    private static let user = "@alice:hs.example"
    private static let deviceID = "DEV_ONE"

    private static func unpaddedBase64(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "=", with: "")
    }

    private static func canonicalJSON(_ object: [String: Any]) throws -> Data {
        func encode(_ value: Any) throws -> String {
            switch value {
            case let string as String:
                let data = try JSONEncoder().encode(string)
                // `JSONEncoder` escapes `/` as `\/`; Matrix canonical JSON forbids escaping `/`.
                return String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\\/", with: "/")
            case let array as [Any]:
                return "[" + (try array.map { try encode($0) }.joined(separator: ",")) + "]"
            case let dict as [String: Any]:
                let keys = dict.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
                let pairs = try keys.map { key -> String in
                    let encodedKey = try encode(key)
                    let encodedVal = try encode(dict[key]!)
                    return "\(encodedKey):\(encodedVal)"
                }
                return "{" + pairs.joined(separator: ",") + "}"
            case let number as Int:
                return String(number)
            case let number as Double:
                return String(number)
            case let bool as Bool:
                return bool ? "true" : "false"
            case is NSNull:
                return "null"
            default:
                throw URLError(.cannotDecodeContentData)
            }
        }
        return Data(try encode(object).utf8)
    }

    private static func sign(_ object: [String: Any], with key: Curve25519.Signing.PrivateKey) throws -> String {
        var stripped = object
        stripped.removeValue(forKey: "signatures")
        stripped.removeValue(forKey: "unsigned")
        let signature = try key.signature(for: canonicalJSON(stripped))
        return unpaddedBase64(signature)
    }

    private struct KeysFixture {
        let master = Curve25519.Signing.PrivateKey()
        let ssk = Curve25519.Signing.PrivateKey()
        let device = Curve25519.Signing.PrivateKey()

        var masterPub: String { CrossSigningTrustTests.unpaddedBase64(master.publicKey.rawRepresentation) }
        var sskPub: String { CrossSigningTrustTests.unpaddedBase64(ssk.publicKey.rawRepresentation) }
        var devicePub: String { CrossSigningTrustTests.unpaddedBase64(device.publicKey.rawRepresentation) }

        func selfSigningObject(signer: Curve25519.Signing.PrivateKey? = nil, masterKeyID: String? = nil) throws -> [String: Any] {
            let signingKey = signer ?? master
            let keyID = masterKeyID ?? "ed25519:\(masterPub)"
            var sskObj: [String: Any] = [
                "user_id": CrossSigningTrustTests.user,
                "usage": ["self_signing"],
                "keys": ["ed25519:\(sskPub)": sskPub],
            ]
            sskObj["signatures"] = [
                CrossSigningTrustTests.user: [keyID: try CrossSigningTrustTests.sign(sskObj, with: signingKey)],
            ]
            return sskObj
        }

        func deviceObject(
            id: String = CrossSigningTrustTests.deviceID,
            userID: String = CrossSigningTrustTests.user,
            includeSelfSig: Bool = true,
            includeSSKSig: Bool = true,
            badSelfSig: Bool = false,
            badSSKSig: Bool = false,
            unsigned: [String: Any]? = nil
        ) throws -> [String: Any] {
            var obj: [String: Any] = [
                "user_id": userID,
                "device_id": id,
                "algorithms": ["m.olm.v1.curve25519-aes-sha2", "m.megolm.v1.aes-sha2"],
                "keys": ["ed25519:\(id)": devicePub],
            ]
            var sigs: [String: String] = [:]
            if includeSelfSig {
                sigs["ed25519:\(id)"] = try CrossSigningTrustTests.sign(obj, with: badSelfSig ? Curve25519.Signing.PrivateKey() : device)
            }
            if includeSSKSig {
                sigs["ed25519:\(sskPub)"] = try CrossSigningTrustTests.sign(obj, with: badSSKSig ? Curve25519.Signing.PrivateKey() : ssk)
            }
            if !sigs.isEmpty {
                obj["signatures"] = [CrossSigningTrustTests.user: sigs]
            }
            if let unsigned {
                obj["unsigned"] = unsigned
            }
            return obj
        }

        func queryData(
            selfSigning: [String: Any]? = nil,
            devices: [String: Any]? = nil,
            includeDeviceKeysRoot: Bool = true,
            failures: [String: Any]? = nil
        ) throws -> Data {
            var root: [String: Any] = [:]
            if let selfSigning {
                root["self_signing_keys"] = [CrossSigningTrustTests.user: selfSigning]
            }
            if includeDeviceKeysRoot {
                root["device_keys"] = [CrossSigningTrustTests.user: devices ?? [:]]
            }
            if let failures {
                root["failures"] = failures
            }
            return try JSONSerialization.data(withJSONObject: root)
        }
    }

    @Test("valid master -> SSK -> device chain yields verified, including with unsigned metadata and ed25519 prefix")
    func validChain() throws {
        let f = KeysFixture()
        let data = try f.queryData(
            selfSigning: f.selfSigningObject(),
            devices: [
                Self.deviceID: f.deviceObject(unsigned: ["device_display_name": "Phone", "rank": 1, "score": 3.5, "nested": ["ok": true]]),
            ]
        )
        let plain = CrossSigningTrust.evaluate(keysQueryJSON: data, ownUserID: Self.user, trustedMasterKey: f.masterPub, deviceIDs: [Self.deviceID])
        let prefixed = CrossSigningTrust.evaluate(keysQueryJSON: data, ownUserID: Self.user, trustedMasterKey: "ed25519:\(f.masterPub)", deviceIDs: [Self.deviceID])
        #expect(plain == [Self.deviceID: .verified])
        #expect(prefixed == [Self.deviceID: .verified])
    }

    @Test("missing device keys, missing or invalid signatures, and mismatched IDs yield unverified")
    func unverifiedDevices() throws {
        let f = KeysFixture()
        let data = try f.queryData(
            selfSigning: f.selfSigningObject(),
            devices: [
                "NO_SSK": try f.deviceObject(id: "NO_SSK", includeSSKSig: false),
                "BAD_SSK": try f.deviceObject(id: "BAD_SSK", badSSKSig: true),
                "NO_SELF": try f.deviceObject(id: "NO_SELF", includeSelfSig: false),
                "BAD_SELF": try f.deviceObject(id: "BAD_SELF", badSelfSig: true),
                "WRONG_DEV": try f.deviceObject(id: "OTHER"),
                "WRONG_USER": try f.deviceObject(id: "WRONG_USER", userID: "@mallory:hs.example"),
            ]
        )
        let ids = ["ABSENT", "NO_SSK", "BAD_SSK", "NO_SELF", "BAD_SELF", "WRONG_DEV", "WRONG_USER"]
        let result = CrossSigningTrust.evaluate(keysQueryJSON: data, ownUserID: Self.user, trustedMasterKey: f.masterPub, deviceIDs: ids)
        for id in ids {
            #expect(result[id] == .unverified, "expected \(id) to be unverified")
        }
    }

    @Test("untrusted master key, missing SSK, malformed JSON, missing device_keys, or server failure yield unknown")
    func unknownWhenIdentityOrQueryFails() throws {
        let f = KeysFixture()
        let validDevice = try f.deviceObject()
        let ids = [Self.deviceID, "SECOND"]

        let wrongMaster = try f.queryData(selfSigning: f.selfSigningObject(signer: Curve25519.Signing.PrivateKey()), devices: [Self.deviceID: validDevice])
        #expect(CrossSigningTrust.evaluate(keysQueryJSON: wrongMaster, ownUserID: Self.user, trustedMasterKey: f.masterPub, deviceIDs: ids) == [Self.deviceID: .unknown, "SECOND": .unknown])

        let noSSK = try f.queryData(selfSigning: nil, devices: [Self.deviceID: validDevice])
        #expect(CrossSigningTrust.evaluate(keysQueryJSON: noSSK, ownUserID: Self.user, trustedMasterKey: f.masterPub, deviceIDs: ids) == [Self.deviceID: .unknown, "SECOND": .unknown])

        let failedServer = try f.queryData(selfSigning: f.selfSigningObject(), devices: [Self.deviceID: validDevice], failures: ["hs.example": ["errcode": "M_UNKNOWN"]])
        #expect(CrossSigningTrust.evaluate(keysQueryJSON: failedServer, ownUserID: Self.user, trustedMasterKey: f.masterPub, deviceIDs: ids) == [Self.deviceID: .unknown, "SECOND": .unknown])

        let noDeviceKeysRoot = try f.queryData(selfSigning: f.selfSigningObject(), includeDeviceKeysRoot: false)
        #expect(CrossSigningTrust.evaluate(keysQueryJSON: noDeviceKeysRoot, ownUserID: Self.user, trustedMasterKey: f.masterPub, deviceIDs: ids) == [Self.deviceID: .unknown, "SECOND": .unknown])

        #expect(CrossSigningTrust.evaluate(keysQueryJSON: Data("{".utf8), ownUserID: Self.user, trustedMasterKey: f.masterPub, deviceIDs: ids) == [Self.deviceID: .unknown, "SECOND": .unknown])
        #expect(CrossSigningTrust.evaluate(keysQueryJSON: Data("{}".utf8), ownUserID: Self.user, trustedMasterKey: "not-base64!", deviceIDs: ids) == [Self.deviceID: .unknown, "SECOND": .unknown])
    }

    @Test("SessionDevice.validatedDisplayName trims valid names and rejects empty, too-long, and control characters")
    func displayNameValidation() throws {
        #expect(try SessionDevice.validatedDisplayName("  My iPhone  ") == "My iPhone")
        let max = String(repeating: "a", count: SessionDevice.maximumDisplayNameLength)
        #expect(try SessionDevice.validatedDisplayName(max) == max)
        #expect(throws: HaloError.invalidInput("DEVICE_NAME_EMPTY")) { try SessionDevice.validatedDisplayName("   \n ") }
        #expect(throws: HaloError.invalidInput("DEVICE_NAME_TOO_LONG")) { try SessionDevice.validatedDisplayName(max + "b") }
        #expect(throws: HaloError.invalidInput("DEVICE_NAME_INVALID")) { try SessionDevice.validatedDisplayName("Phone\u{0007}") }
        #expect(throws: HaloError.invalidInput("DEVICE_NAME_INVALID")) { try SessionDevice.validatedDisplayName("Line1\nLine2") }
    }
}
