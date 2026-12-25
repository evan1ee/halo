import Foundation
import HaloFoundation

/// A kind of interactive object, `<category>.<type>`.
public struct InteractiveKind: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public var description: String { rawValue }

    public static let dice = InteractiveKind(rawValue: "play.dice")
    public static let effect = InteractiveKind(rawValue: "express.effect")
    public static let list = InteractiveKind(rawValue: "organize.list")
    public static let ledger = InteractiveKind(rawValue: "manage.ledger")
    public static let wheel = InteractiveKind(rawValue: "play.wheel")
    /// A Halo Coin transfer notice: a notification about a settled transfer, never a ledger record.
    public static let coinTransfer = InteractiveKind(rawValue: "manage.coin")
}

/// How an event takes part in an interactive object.
public enum InteractiveRole: String, Sendable, Equatable, Codable {
    /// An `m.room.message` that creates the object; its event ID is the object's identity.
    case root
    /// A silent `one.mbm.halo.interactive.update` event (or the `m.notice` contingency form) carrying one operation.
    case update
    /// An `m.text` message carrying one operation that must reach a person (it mentions them).
    case notifyUpdate
}

/// The Halo object of one event, decoded but with `data` still raw: a kind module decodes it.
public struct InteractiveEnvelope: Sendable, Equatable, Codable {
    public let role: InteractiveRole
    public let kind: InteractiveKind
    /// The kind's schema major version.
    public let version: Int
    /// Operation name; updates and notify-updates only.
    public let op: String?
    /// Client-generated idempotency key; updates and notify-updates only.
    public let opID: String?
    /// The `data` object, as JSON.
    public let data: Data
    /// The root this operation is about (`m.relates_to` with `m.reference`); nil for roots.
    public let relatesTo: EventID?

    public init(role: InteractiveRole, kind: InteractiveKind, version: Int, op: String? = nil, opID: String? = nil,
                data: Data, relatesTo: EventID? = nil) {
        self.role = role
        self.kind = kind
        self.version = version
        self.op = op
        self.opID = opID
        self.data = data
        self.relatesTo = relatesTo
    }
}

/// One interactive event (root or operation) as it appeared in the room: the envelope plus the Matrix facts that are
/// authoritative.
public struct InteractiveEvent: Sendable, Equatable {
    public let eventID: EventID
    public let sender: UserID
    /// `origin_server_ts`, milliseconds.
    public let timestamp: Int64
    public let envelope: InteractiveEnvelope
    public let isRedacted: Bool
    public let origin: EventOrigin

    public init(eventID: EventID, sender: UserID, timestamp: Int64, envelope: InteractiveEnvelope, isRedacted: Bool = false, origin: EventOrigin = .proven) {
        self.eventID = eventID
        self.sender = sender
        self.timestamp = timestamp
        self.envelope = envelope
        self.isRedacted = isRedacted
        self.origin = origin
    }

    public func with(origin: EventOrigin) -> InteractiveEvent {
        InteractiveEvent(eventID: eventID, sender: sender, timestamp: timestamp, envelope: envelope, isRedacted: isRedacted, origin: origin)
    }
}

/// What Halo sends: the transport (root, update or notify-update) is chosen by `role` in the adapter.
public struct OutgoingInteractive: Sendable, Equatable {
    public let role: InteractiveRole
    /// Fallback sentence for roots and notify-updates (English); unused for updates.
    public let body: String
    public let mentions: [UserID]
    public let relatesTo: EventID?
    /// The `one.mbm.halo.interactive` object, JSON-encoded (`InteractiveCodec.encode`).
    public let payload: Data

    public init(role: InteractiveRole, body: String = "", mentions: [UserID] = [], relatesTo: EventID? = nil, payload: Data) {
        self.role = role
        self.body = body
        self.mentions = mentions
        self.relatesTo = relatesTo
        self.payload = payload
    }

    /// Whether others count it only from a sender they can tell (`InteractiveReducer.provenKinds`).
    public var needsProof: Bool {
        let object = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any]  // best-effort: sending refuses what isn't JSON
        return (object?["kind"] as? String).map { InteractiveReducer.provenKinds.contains(InteractiveKind(rawValue: $0)) } ?? false
    }
}
