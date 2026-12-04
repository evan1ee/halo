import Foundation
import HaloFoundation

/// One Coin event ready to queue (docs/coin/CLIENT.md §2): its type and canonical content, relation included. Built only here, so
/// every sender (an open timeline, the coordinator loop) puts the same bytes on the wire.
public struct CoinOutgoing: Sendable, Equatable {
    public let type: CoinEventType
    public let content: CoinWire.Object

    /// From stored canonical JSON (the outbox); nil when it isn't a JSON object.
    public init?(type: CoinEventType, contentJSON: Data) {
        guard case .object(let object)? = try? CanonicalJSON.parse(contentJSON) else { return nil }
        self.init(type: type, content: object)
    }

    init(type: CoinEventType, content: CoinWire.Object) {
        self.type = type
        self.content = content
    }

    /// The content as queued: canonical JSON (PROTOCOL §5), so what the sender hashed is what readers parse.
    public var contentJSON: Data { CanonicalJSON.encode(.object(content)) }

    public static func genesis(_ genesis: CoinWire.Genesis) -> CoinOutgoing {
        CoinOutgoing(type: .config, content: CoinWire.content(of: genesis))
    }

    public static func entry(_ entry: CoinWire.Entry, ledger: EventID) -> CoinOutgoing {
        CoinOutgoing(type: entry.operation.eventType, content: CoinWire.content(of: entry, ledger: ledger))
    }

    public static func intent(_ intent: CoinWire.Intent, ledger: EventID) -> CoinOutgoing {
        CoinOutgoing(type: .intent, content: CoinWire.content(of: intent, ledger: ledger))
    }

    /// The hash this entry will have once sent by `sender` in `room` (PROTOCOL §5); the coordinator records it before queueing.
    public func hash(sender: UserID, room: RoomID, ledger: EventID?) -> String {
        CoinHash.entryHash(type: type.rawValue, content: content, sender: sender, room: room, ledger: ledger)
    }
}

extension CoinEvent {
    /// A Coin event from what the SDK gives: the decrypted `content` JSON (or nothing when redacted or undecryptable). Returns nil
    /// for a type that isn't a Coin type. Content that isn't strict canonical-subset JSON (PROTOCOL §5) is kept as an empty
    /// object, which the reducer reports as `malformed`.
    public static func decoded(eventID: EventID, room: RoomID, sender: UserID, senderDevice: DeviceID?, timestamp: Int64,
                               type: String?, contentJSON: Data?, isRedacted: Bool = false, relatesTo: EventID? = nil) -> CoinEvent? {
        if let type, CoinEventType(rawValue: type) == nil { return nil }
        let payload: Payload
        var relation = relatesTo
        if isRedacted {
            payload = .redacted
        } else if let contentJSON, type != nil {
            let value = (try? CanonicalJSON.parse(contentJSON)) ?? .object([:])
            if case .object(let object) = value, let target = CoinWire.reference(in: object) { relation = target }
            payload = .content(value)
        } else {
            payload = .undecryptable
        }
        return CoinEvent(eventID: eventID, room: room, sender: sender, senderDevice: senderDevice, timestamp: timestamp, type: type,
                         relatesTo: relation, payload: payload)
    }
}

/// Queues Coin events through the SDK's send queue (CLIENT §2). Implemented by `MatrixCoinTransport`.
public protocol CoinTransportPort: Sendable {
    /// Returns once queued. Throws `.invalidInput("COIN_ROOM_NOT_ENCRYPTED")` for an unencrypted room (nothing is queued) and
    /// `.notFound` when the room isn't known or joined.
    func send(_ event: CoinOutgoing, to room: RoomID) async throws(HaloError)
    /// Queues a notify `m.text` (D190) through the same send queue.
    func notify(_ notice: CoinNotice, in room: RoomID) async throws(HaloError)
    /// Sets the ledger's discovery marker in its room's state (PROTOCOL §4.7). Throws `.forbidden` when the sender's power
    /// level doesn't allow it.
    func declare(ledger: EventID, in room: RoomID) async throws(HaloError)
    /// The discovery markers in the state of `rooms` (every joined room when nil), each with the envelope of the event it names.
    /// Read from the device's copy of room state; the envelope is asked of the SDK only for a marker whose ledger isn't in `known`.
    func markers(in rooms: Set<RoomID>?, known: Set<EventID>) async throws(HaloError) -> [CoinMarkerRead]
}

/// Everything the server and the SDK have for one ledger (CLIENT §4).
public struct CoinLedgerRead: Sendable, Equatable, Codable {
    /// The genesis, if it could be read.
    public var genesis: CoinEvent?
    /// Every other event related to the genesis that could be read, decrypted or not.
    public var events: [CoinEvent]
    /// Related event IDs the server lists but the read never saw (a gap for the reducer).
    public var missing: Set<EventID>
    /// The read stopped at its bound before the end of the ledger.
    public var truncated: Bool

    public init(genesis: CoinEvent?, events: [CoinEvent], missing: Set<EventID> = [], truncated: Bool = false) {
        self.genesis = genesis
        self.events = events
        self.missing = missing
        self.truncated = truncated
    }
}

/// Reads one ledger from the server and the SDK: `/relations` of the genesis for the full list, a forward timeline for the
/// contents (CLIENT §4). Implemented by `MatrixCoinLedgerSource`.
public protocol CoinLedgerSourcePort: Sendable {
    func read(ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinLedgerRead
}
