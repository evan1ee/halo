import Foundation
import HaloFoundation

/// One badge event ready to queue: its type and canonical content. Built only here, so every sender puts the same bytes on the
/// wire and the anchor hash is computed over exactly what readers parse.
public struct HaloBadgeOutgoing: Sendable, Equatable {
    public let type: HaloBadgeEventType
    public let content: [String: CanonicalJSON.Value]

    init(type: HaloBadgeEventType, content: [String: CanonicalJSON.Value]) {
        self.type = type
        self.content = content
    }

    /// From stored canonical JSON (the outbox); nil when it isn't a JSON object.
    public init?(type: HaloBadgeEventType, contentJSON: Data) {
        guard case .object(let object)? = try? CanonicalJSON.parse(contentJSON) else { return nil }
        self.init(type: type, content: object)
    }

    public var contentJSON: Data { CanonicalJSON.encode(.object(content)) }

    /// The hash its anchor must carry once `sender` sends it in `room`.
    public func hash(sender: UserID, room: RoomID) -> String {
        HaloBadgeWire.hash(type: type.rawValue, content: content, sender: sender, room: room)
    }
}

/// Encoding and strict decoding of `one.mbm.halo.badge.*` content (docs/badge/DESIGN.md §3). Pure; works on Linux.
public enum HaloBadgeWire {
    // MARK: Hash and anchor

    /// Lowercase hex SHA-256 of the canonical `{"content": <content without m.relates_to>, "room", "sender", "type"}`.
    /// The relation is left out because E2EE moves it to the cleartext wrapper, where readers may or may not see it inside the
    /// decrypted content; every target that matters is repeated as a plain field (`award`) and so is covered. The random `salt`
    /// in admin content stops a homeserver from guessing short content from the cleartext anchor hash.
    public static func hash(type: String, content: [String: CanonicalJSON.Value], sender: UserID, room: RoomID) -> String {
        var hashed = content
        hashed.removeValue(forKey: HaloBadgeProtocol.relationKey)
        let object: [String: CanonicalJSON.Value] = [
            "content": .object(hashed), "room": .string(room.rawValue), "sender": .string(sender.rawValue), "type": .string(type),
        ]
        return hex(HaloSHA256.digest(Array(CanonicalJSON.encode(.object(object)))))
    }

    public static func isHash(_ text: String) -> Bool {
        text.utf8.count == 64 && text.utf8.allSatisfy { (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }
    }

    public static func anchorContentJSON(event: EventID, hash: String) -> Data {
        CanonicalJSON.encode(.object(["v": .integer(HaloBadgeProtocol.version), "event_id": .string(event.rawValue), "hash": .string(hash)]))
    }

    /// 8–64 of `A-Z a-z 0-9 _ -`: badge IDs, award IDs, salts and op IDs.
    public static func isIdentifier(_ text: String) -> Bool {
        HaloBadgeProtocol.identifierLength.contains(text.utf8.count)
            && text.utf8.allSatisfy { (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) || $0 == 0x5F || $0 == 0x2D }
    }

    /// A fresh random identifier (128 bits, base64url without padding).
    public static func newIdentifier<G: RandomNumberGenerator>(using generator: inout G) -> String {
        let bytes = (0..<16).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
        return Data(bytes).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    // MARK: Builders

    public static func definition(_ definition: HaloBadgeDefinition, salt: String) throws(HaloError) -> HaloBadgeOutgoing {
        try validate(definition)
        guard isIdentifier(salt) else { throw .invalidInput("BADGE_SALT") }
        return HaloBadgeOutgoing(type: .definition, content: [
            "v": .integer(HaloBadgeProtocol.version), "badge_id": .string(definition.badgeID), "rev": .integer(definition.revision),
            "status": .string(definition.status.rawValue), "name": .string(definition.name), "description": .string(definition.description),
            "artwork": artworkValue(definition.artwork), "salt": .string(salt),
        ])
    }

    public static func award(_ award: HaloBadgeAward, salt: String) throws(HaloError) -> HaloBadgeOutgoing {
        try validate(award)
        guard isIdentifier(salt) else { throw .invalidInput("BADGE_SALT") }
        var content: [String: CanonicalJSON.Value] = [
            "v": .integer(HaloBadgeProtocol.version), "award_id": .string(award.awardID), "badge_id": .string(award.badgeID),
            "definition": .string(award.definition.rawValue), "recipients": .array(award.recipients.map { .string($0.rawValue) }),
            "salt": .string(salt),
        ]
        if let message = award.message { content["message"] = .string(message) }
        return HaloBadgeOutgoing(type: .award, content: content)
    }

    public static func response(_ response: HaloBadgeResponse) throws(HaloError) -> HaloBadgeOutgoing {
        guard isIdentifier(response.opID) else { throw .invalidInput("BADGE_OP_ID") }
        return HaloBadgeOutgoing(type: .response, content: [
            "v": .integer(HaloBadgeProtocol.version), "award": .string(response.award.rawValue), "answer": .string(response.answer.rawValue),
            "op_id": .string(response.opID), HaloBadgeProtocol.relationKey: reference(response.award),
        ])
    }

    public static func revoke(_ revocation: HaloBadgeRevocation, salt: String) throws(HaloError) -> HaloBadgeOutgoing {
        guard isIdentifier(revocation.awardID) else { throw .invalidInput("BADGE_AWARD_ID") }
        guard isIdentifier(salt) else { throw .invalidInput("BADGE_SALT") }
        if let reason = revocation.reason, reason.count > HaloBadgeProtocol.maximumReasonLength { throw .invalidInput("BADGE_REASON_LENGTH") }
        var content: [String: CanonicalJSON.Value] = [
            "v": .integer(HaloBadgeProtocol.version), "award": .string(revocation.award.rawValue), "award_id": .string(revocation.awardID),
            "recipient": .string(revocation.recipient.rawValue), "salt": .string(salt), HaloBadgeProtocol.relationKey: reference(revocation.award),
        ]
        if let reason = revocation.reason { content["reason"] = .string(reason) }
        return HaloBadgeOutgoing(type: .revoke, content: content)
    }

    // MARK: Decoding (strict; nil = malformed)

    public static func decodeDefinition(_ value: CanonicalJSON.Value) -> HaloBadgeDefinition? {
        guard let object = versioned(value), let badgeID = object["badge_id"]?.string, isIdentifier(badgeID),
              let revision = object["rev"]?.integer, revision >= 1,
              let status = object["status"]?.string.flatMap(HaloBadgeStatus.init(rawValue:)),
              let name = object["name"]?.string, let description = object["description"]?.string,
              let artwork = object["artwork"].flatMap(decodeArtwork), object["salt"]?.string.map(isIdentifier) == true else { return nil }
        let definition = HaloBadgeDefinition(badgeID: badgeID, revision: revision, status: status, name: name, description: description, artwork: artwork)
        return (try? validate(definition)) == nil ? nil : definition
    }

    public static func decodeAward(_ value: CanonicalJSON.Value) -> HaloBadgeAward? {
        guard let object = versioned(value), let awardID = object["award_id"]?.string, let badgeID = object["badge_id"]?.string,
              let definition = object["definition"]?.string.flatMap({ try? EventID($0) }), let list = object["recipients"]?.array,
              object["salt"]?.string.map(isIdentifier) == true else { return nil }
        let recipients = list.compactMap { $0.string.flatMap { try? UserID($0) } }
        guard recipients.count == list.count else { return nil }
        let message: String?
        switch object["message"] {
        case nil: message = nil
        case .string(let text)?: message = text
        default: return nil
        }
        let award = HaloBadgeAward(awardID: awardID, badgeID: badgeID, definition: definition, recipients: recipients, message: message)
        return (try? validate(award)) == nil ? nil : award
    }

    /// `relatesTo` is the cleartext relation the server saw; when known it must agree with the `award` field.
    public static func decodeResponse(_ value: CanonicalJSON.Value, relatesTo: EventID?) -> HaloBadgeResponse? {
        guard let object = versioned(value), let award = object["award"]?.string.flatMap({ try? EventID($0) }),
              let answer = object["answer"]?.string.flatMap(HaloBadgeAnswer.init(rawValue:)),
              let opID = object["op_id"]?.string, isIdentifier(opID), relatesTo == nil || relatesTo == award else { return nil }
        return HaloBadgeResponse(award: award, answer: answer, opID: opID)
    }

    public static func decodeRevoke(_ value: CanonicalJSON.Value, relatesTo: EventID?) -> HaloBadgeRevocation? {
        guard let object = versioned(value), let award = object["award"]?.string.flatMap({ try? EventID($0) }),
              let awardID = object["award_id"]?.string, isIdentifier(awardID),
              let recipient = object["recipient"]?.string.flatMap({ try? UserID($0) }),
              object["salt"]?.string.map(isIdentifier) == true, relatesTo == nil || relatesTo == award else { return nil }
        let reason: String?
        switch object["reason"] {
        case nil: reason = nil
        case .string(let text)? where text.count <= HaloBadgeProtocol.maximumReasonLength: reason = text
        default: return nil
        }
        return HaloBadgeRevocation(award: award, awardID: awardID, recipient: recipient, reason: reason)
    }

    // MARK: Validation

    static func validate(_ definition: HaloBadgeDefinition) throws(HaloError) {
        guard isIdentifier(definition.badgeID) else { throw .invalidInput("BADGE_ID") }
        guard definition.revision >= 1 else { throw .invalidInput("BADGE_REVISION") }
        let name = definition.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name == definition.name, name.count <= HaloBadgeProtocol.maximumNameLength else { throw .invalidInput("BADGE_NAME") }
        guard definition.description.count <= HaloBadgeProtocol.maximumDescriptionLength else { throw .invalidInput("BADGE_DESCRIPTION_LENGTH") }
        guard HaloBadgeTemplate.isSymbolName(definition.artwork.frame.symbol) else { throw .invalidInput("BADGE_SYMBOL") }
        if case .image(let image) = definition.artwork {
            guard image.source.mxc?.hasPrefix("mxc://") == true, image.width > 0, image.height > 0 else { throw .invalidInput("BADGE_IMAGE") }
        }
    }

    static func validate(_ award: HaloBadgeAward) throws(HaloError) {
        guard isIdentifier(award.awardID) else { throw .invalidInput("BADGE_AWARD_ID") }
        guard isIdentifier(award.badgeID) else { throw .invalidInput("BADGE_ID") }
        guard (1...HaloBadgeProtocol.maximumRecipients).contains(award.recipients.count) else { throw .invalidInput("BADGE_RECIPIENTS") }
        guard Set(award.recipients).count == award.recipients.count else { throw .invalidInput("BADGE_RECIPIENTS_DUPLICATE") }
        if let message = award.message, message.count > HaloBadgeProtocol.maximumMessageLength { throw .invalidInput("BADGE_MESSAGE_LENGTH") }
    }

    // MARK: Helpers

    private static func versioned(_ value: CanonicalJSON.Value) -> [String: CanonicalJSON.Value]? {
        guard let object = value.object, object["v"]?.integer == HaloBadgeProtocol.version,
              CanonicalJSON.encode(value).count <= HaloBadgeProtocol.maximumContentBytes else { return nil }
        return object
    }

    private static func reference(_ event: EventID) -> CanonicalJSON.Value {
        .object(["rel_type": .string("m.reference"), "event_id": .string(event.rawValue)])
    }

    private static func templateValue(_ template: HaloBadgeTemplate) -> CanonicalJSON.Value {
        .object(["shape": .string(template.shape.rawValue), "material": .string(template.material.rawValue), "symbol": .string(template.symbol)])
    }

    private static func artworkValue(_ artwork: HaloBadgeArtwork) -> CanonicalJSON.Value {
        switch artwork {
        case .template(let template):
            return .object(["template": templateValue(template)])
        case .image(let image):
            var object: [String: CanonicalJSON.Value] = [
                "w": .integer(image.width), "h": .integer(image.height), "frame": templateValue(image.frame),
            ]
            switch image.source {
            case .encrypted(let file): object["file"] = file
            case .plain(let url): object["url"] = .string(url)
            }
            if let blurhash = image.blurhash { object["blurhash"] = .string(blurhash) }
            return .object(["image": .object(object)])
        }
    }

    /// Unknown shapes or materials degrade to a round gold medal: a newer client's artwork still shows as a badge.
    private static func decodeTemplate(_ value: CanonicalJSON.Value) -> HaloBadgeTemplate? {
        guard let symbol = value["symbol"]?.string, HaloBadgeTemplate.isSymbolName(symbol) else { return nil }
        return HaloBadgeTemplate(shape: value["shape"]?.string.flatMap(HaloBadgeShape.init(rawValue:)) ?? .medal,
                                 material: value["material"]?.string.flatMap(HaloBadgeMaterial.init(rawValue:)) ?? .gold, symbol: symbol)
    }

    private static func decodeArtwork(_ value: CanonicalJSON.Value) -> HaloBadgeArtwork? {
        if let template = value["template"] { return decodeTemplate(template).map(HaloBadgeArtwork.template) }
        guard let image = value["image"], let frame = image["frame"].flatMap(decodeTemplate), let width = image["w"]?.integer,
              let height = image["h"]?.integer else { return nil }
        let source: HaloBadgeImage.Source
        if let file = image["file"], file.object != nil { source = .encrypted(file) } else if let url = image["url"]?.string { source = .plain(url) } else {
            return nil
        }
        return .image(HaloBadgeImage(source: source, width: width, height: height, blurhash: image["blurhash"]?.string, frame: frame))
    }

    private static func hex(_ bytes: [UInt8]) -> String {
        let digits = Array("0123456789abcdef".utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count * 2)
        for byte in bytes {
            out.append(digits[Int(byte >> 4)])
            out.append(digits[Int(byte & 0x0F)])
        }
        return String(decoding: out, as: UTF8.self)
    }
}
