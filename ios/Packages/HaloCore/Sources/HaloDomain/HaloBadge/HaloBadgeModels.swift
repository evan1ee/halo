import Foundation
import HaloFoundation

/// Halo Badge protocol constants (docs/badge/DESIGN.md, ADR-0033). Swift types use the `HaloBadge` prefix because a bare
/// `Badge` already means the app-icon unread count (`BadgePort`, `BadgeCalculator`). Pure; works on Linux.
public enum HaloBadgeProtocol {
    public static let version: Int64 = 1
    public static let relationKey = "m.relates_to"
    public static let maximumContentBytes = 32_768
    public static let maximumNameLength = 48
    public static let maximumDescriptionLength = 500
    public static let maximumMessageLength = 1_000
    public static let maximumReasonLength = 500
    public static let maximumRecipients = 50
    /// The power level "Set up Badges" requires for anchors: room admins.
    public static let adminLevel: Int64 = 100
    /// Random IDs and salts: 8–64 of `A-Z a-z 0-9 _ -`.
    static let identifierLength = 8...64
}

/// The timeline event types. The anchor is the only state event.
public enum HaloBadgeEventType: String, Sendable, CaseIterable {
    case definition = "one.mbm.halo.badge.definition"
    case award = "one.mbm.halo.badge.award"
    case response = "one.mbm.halo.badge.response"
    case revoke = "one.mbm.halo.badge.revoke"

    /// Cleartext, power-level-gated, write-once proof that an administrative event was sent by someone allowed to.
    public static let anchor = "one.mbm.halo.badge.anchor"
    /// Key on the notify `m.text` that names the award it announces.
    public static let notifyKey = "one.mbm.halo.badge.notify"

    /// Administrative events count only with a matching anchor; a response needs none (its sender is the recipient).
    public var needsAnchor: Bool { self != .response }

    public static func isProtocolEvent(_ type: String?) -> Bool {
        guard let type else { return false }
        return type.hasPrefix("one.mbm.halo.badge.")
    }
}

// MARK: Artwork

public enum HaloBadgeShape: String, Sendable, CaseIterable, Hashable {
    case medal, shield, hexagon, rosette
}

public enum HaloBadgeMaterial: String, Sendable, CaseIterable, Hashable {
    case gold, silver, bronze, roseGold = "rose_gold", graphite
    case enamelRuby = "enamel_ruby", enamelSapphire = "enamel_sapphire", enamelEmerald = "enamel_emerald", enamelAmethyst = "enamel_amethyst"
}

/// A built-in medal: shape, material and an engraved SF Symbol. Unknown shapes or materials from a newer client fall back
/// to a round gold medal rather than invalidating the badge.
public struct HaloBadgeTemplate: Sendable, Hashable {
    public var shape: HaloBadgeShape
    public var material: HaloBadgeMaterial
    /// An SF Symbol name (`a-z 0-9 .`); the renderer falls back to a star when the symbol doesn't exist on the device.
    public var symbol: String

    public init(shape: HaloBadgeShape, material: HaloBadgeMaterial, symbol: String) {
        self.shape = shape
        self.material = material
        self.symbol = symbol
    }

    static func isSymbolName(_ text: String) -> Bool {
        (1...64).contains(text.utf8.count) && text.utf8.allSatisfy { (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) || $0 == 0x2E }
    }
}

/// Custom artwork: an uploaded image, always drawn inside a medal frame so every badge belongs to one family.
public struct HaloBadgeImage: Sendable, Hashable {
    public enum Source: Sendable, Hashable {
        /// `EncryptedFile` JSON (encrypted rooms), kept as given; its `url` is an `mxc://` URI.
        case encrypted(CanonicalJSON.Value)
        /// A plain `mxc://` URI (unencrypted rooms).
        case plain(String)

        public var mxc: String? {
            switch self {
            case .encrypted(let file): file["url"]?.string
            case .plain(let url): url
            }
        }
    }

    public var source: Source
    public var width: Int64
    public var height: Int64
    public var blurhash: String?
    public var frame: HaloBadgeTemplate

    public init(source: Source, width: Int64, height: Int64, blurhash: String?, frame: HaloBadgeTemplate) {
        self.source = source
        self.width = width
        self.height = height
        self.blurhash = blurhash
        self.frame = frame
    }
}

public enum HaloBadgeArtwork: Sendable, Hashable {
    case template(HaloBadgeTemplate)
    case image(HaloBadgeImage)

    /// The medal the artwork sits in: the template itself, or the image's frame.
    public var frame: HaloBadgeTemplate {
        switch self {
        case .template(let template): template
        case .image(let image): image.frame
        }
    }
}

// MARK: Records

public enum HaloBadgeStatus: String, Sendable, Hashable {
    case active, archived
}

/// One revision of a badge, as written. Awards pin the revision they were issued with.
public struct HaloBadgeDefinition: Sendable, Hashable {
    public let badgeID: String
    public let revision: Int64
    public let status: HaloBadgeStatus
    public let name: String
    public let description: String
    public let artwork: HaloBadgeArtwork

    public init(badgeID: String, revision: Int64, status: HaloBadgeStatus, name: String, description: String, artwork: HaloBadgeArtwork) {
        self.badgeID = badgeID
        self.revision = revision
        self.status = status
        self.name = name
        self.description = description
        self.artwork = artwork
    }
}

public struct HaloBadgeAward: Sendable, Hashable {
    public let awardID: String
    public let badgeID: String
    /// The definition revision event the award was issued with.
    public let definition: EventID
    public let recipients: [UserID]
    public let message: String?

    public init(awardID: String, badgeID: String, definition: EventID, recipients: [UserID], message: String?) {
        self.awardID = awardID
        self.badgeID = badgeID
        self.definition = definition
        self.recipients = recipients
        self.message = message
    }
}

public enum HaloBadgeAnswer: String, Sendable, Hashable {
    case accept, decline
}

public struct HaloBadgeResponse: Sendable, Hashable {
    public let award: EventID
    public let answer: HaloBadgeAnswer
    public let opID: String

    public init(award: EventID, answer: HaloBadgeAnswer, opID: String) {
        self.award = award
        self.answer = answer
        self.opID = opID
    }
}

public struct HaloBadgeRevocation: Sendable, Hashable {
    public let award: EventID
    public let awardID: String
    public let recipient: UserID
    public let reason: String?

    public init(award: EventID, awardID: String, recipient: UserID, reason: String?) {
        self.award = award
        self.awardID = awardID
        self.recipient = recipient
        self.reason = reason
    }
}

// MARK: Inputs from the adapter

/// One badge timeline event as the adapter read it (decrypted by the SDK). The reducer trusts only these Matrix facts and the content.
public struct HaloBadgeEvent: Sendable, Hashable {
    public enum Payload: Sendable, Hashable {
        case content(CanonicalJSON.Value)
        case redacted
        /// No key yet: only the cleartext sender and relation are known.
        case undecryptable
    }

    public let eventID: EventID
    public let room: RoomID
    /// As the homeserver names it; `origin` says whether that is known to be true.
    public let sender: UserID
    /// `origin_server_ts`, milliseconds: orders lifecycle steps and is shown as the award date.
    public let timestamp: Int64
    /// Nil when the event couldn't be decrypted.
    public let type: String?
    public let relatesTo: EventID?
    public let payload: Payload
    public let origin: EventOrigin

    public init(eventID: EventID, room: RoomID, sender: UserID, timestamp: Int64, type: String?, relatesTo: EventID?, payload: Payload,
                origin: EventOrigin = .proven) {
        self.eventID = eventID
        self.room = room
        self.sender = sender
        self.timestamp = timestamp
        self.type = type
        self.relatesTo = relatesTo
        self.payload = payload
        self.origin = origin
    }

    public func with(origin: EventOrigin) -> HaloBadgeEvent {
        HaloBadgeEvent(eventID: eventID, room: room, sender: sender, timestamp: timestamp, type: type, relatesTo: relatesTo, payload: payload, origin: origin)
    }
}

/// One `one.mbm.halo.badge.anchor` state event from the device's copy of room state.
public struct HaloBadgeAnchor: Sendable, Hashable {
    public enum Key: Sendable, Hashable {
        case definition(badgeID: String, revision: Int64)
        case award(awardID: String)
        case revoke(awardID: String, recipient: UserID)

        public var stateKey: String {
            switch self {
            case .definition(let badgeID, let revision): "def:\(badgeID):\(revision)"
            case .award(let awardID): "award:\(awardID)"
            case .revoke(let awardID, let recipient): "revoke:\(awardID):\(recipient.rawValue)"
            }
        }

        /// Nil for any state key Halo doesn't write.
        public init?(stateKey: String) {
            let parts = stateKey.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            switch parts.first {
            case "def":
                guard parts.count == 3, HaloBadgeWire.isIdentifier(parts[1]), let revision = Int64(parts[2]), revision >= 1,
                      String(revision) == parts[2] else { return nil }
                self = .definition(badgeID: parts[1], revision: revision)
            case "award":
                guard parts.count == 2, HaloBadgeWire.isIdentifier(parts[1]) else { return nil }
                self = .award(awardID: parts[1])
            case "revoke":
                guard parts.count == 3, HaloBadgeWire.isIdentifier(parts[1]), let recipient = try? UserID(parts[2]) else { return nil }
                self = .revoke(awardID: parts[1], recipient: recipient)
            default:
                return nil
            }
        }
    }

    public let room: RoomID
    public let stateKey: String
    public let sender: UserID
    public let contentJSON: Data

    public init(room: RoomID, stateKey: String, sender: UserID, contentJSON: Data) {
        self.room = room
        self.stateKey = stateKey
        self.sender = sender
        self.contentJSON = contentJSON
    }

    public var key: Key? { Key(stateKey: stateKey) }

    /// The anchored event and hash; nil when the content isn't a v1 anchor (or was blanked by an overwrite).
    public var target: (eventID: EventID, hash: String)? {
        guard case .object(let object)? = try? CanonicalJSON.parse(contentJSON), object["v"]?.integer == HaloBadgeProtocol.version,
              let eventID = object["event_id"]?.string.flatMap({ try? EventID($0) }), let hash = object["hash"]?.string,
              HaloBadgeWire.isHash(hash) else { return nil }
        return (eventID, hash)
    }
}
