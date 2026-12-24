import Foundation
import HaloFoundation

/// How a Coin event is kept in the projection and in held index operations: the content as canonical
/// JSON text, so it reads back to the same value and the same hash.
extension CoinEvent: Codable {
    private enum CodingKeys: String, CodingKey { case eventID, room, sender, senderDevice, timestamp, type, relatesTo, state, content, unproven }

    /// `content`, `redacted` or `undecryptable`.
    public var storedState: String {
        switch payload {
        case .content: "content"
        case .redacted: "redacted"
        case .undecryptable: "undecryptable"
        }
    }

    /// The canonical content text; nil unless the payload is content.
    public var storedContent: String? {
        guard case .content(let value) = payload else { return nil }
        return String(decoding: CanonicalJSON.encode(value), as: UTF8.self)
    }

    /// The payload from its stored form; content that no longer parses is kept as an empty (malformed) object.
    public static func payload(state: String, content: String?) -> Payload {
        switch state {
        case "redacted": return .redacted
        case "undecryptable": return .undecryptable
        default: return .content(content.flatMap { try? CanonicalJSON.parse(Data($0.utf8)) } ?? .object([:]))
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(eventID: try container.decode(EventID.self, forKey: .eventID), room: try container.decode(RoomID.self, forKey: .room),
                  sender: try container.decode(UserID.self, forKey: .sender),
                  senderDevice: try container.decodeIfPresent(DeviceID.self, forKey: .senderDevice),
                  timestamp: try container.decode(Int64.self, forKey: .timestamp), type: try container.decodeIfPresent(String.self, forKey: .type),
                  relatesTo: try container.decodeIfPresent(EventID.self, forKey: .relatesTo),
                  payload: Self.payload(state: try container.decode(String.self, forKey: .state),
                                        content: try container.decodeIfPresent(String.self, forKey: .content)),
                  isProven: try container.decodeIfPresent(Bool.self, forKey: .unproven) != true)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(eventID, forKey: .eventID)
        try container.encode(room, forKey: .room)
        try container.encode(sender, forKey: .sender)
        try container.encodeIfPresent(senderDevice, forKey: .senderDevice)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encodeIfPresent(relatesTo, forKey: .relatesTo)
        try container.encode(storedState, forKey: .state)
        try container.encodeIfPresent(storedContent, forKey: .content)
        if !isProven { try container.encode(true, forKey: .unproven) }
    }

    /// The ledger this event belongs to: its relation, or itself for a genesis.
    public var ledgerID: EventID? {
        if let relatesTo { return relatesTo }
        if type == CoinEventType.config.rawValue, case .content = payload { return eventID }
        return nil
    }

    /// Which of two copies of one event the projection keeps: redacted beats content beats undecryptable, and
    /// proven content beats unproven: a device that is signed later proves what it sent before.
    public static func preferred(_ lhs: CoinEvent, over rhs: CoinEvent) -> Bool {
        func rank(_ event: CoinEvent) -> Int {
            switch event.payload {
            case .redacted: 3
            case .content: event.isProven ? 2 : 1
            case .undecryptable: 0
            }
        }
        return rank(lhs) >= rank(rhs)
    }
}

/// One ledger as the projection holds it: its genesis and every event related to it. Never a balance: callers reduce
/// with `CoinReducer` each time.
public struct CoinIndexedLedger: Sendable, Equatable {
    public let genesis: CoinEvent
    public let events: [CoinEvent]

    public init(genesis: CoinEvent, events: [CoinEvent]) {
        self.genesis = genesis
        self.events = events
    }

    public var ledgerID: EventID { genesis.eventID }
    public var room: RoomID { genesis.room }

    /// A readable start whose sender isn't proven: the ledger exists, but nothing about it can be shown.
    public var isStartUnproven: Bool { !genesis.isProven && genesis.type == CoinEventType.config.rawValue && genesis.storedContent != nil }

    /// Whether the SDK may prove more of it when asked again: a device can be signed after it sent.
    public var hasUnprovenContent: Bool { ([genesis] + events).contains { !$0.isProven && $0.storedContent != nil } }

    /// The ledger's state; nil when the genesis is invalid.
    public func reduced() -> CoinLedgerState? { CoinReducer.reduce(genesis: genesis, events: events) }

    /// One ledger per room: of the valid geneses a room has, the one with the earliest
    /// `(origin_server_ts, event ID)` is the room's ledger; every client that has the same geneses picks the same one.
    /// The others are ignored: never shown, requested on, appended to or settled.
    public static func roomLedgers(_ ledgers: [CoinIndexedLedger]) -> [CoinIndexedLedger] {
        var first: [RoomID: (ledger: CoinIndexedLedger, key: (Int64, String))] = [:]
        for ledger in ledgers where ledger.reduced() != nil {
            let key = (ledger.genesis.timestamp, ledger.ledgerID.rawValue)
            if let current = first[ledger.room], !(key < current.key) { continue }
            first[ledger.room] = (ledger, key)
        }
        return ledgers.filter { first[$0.room]?.ledger.ledgerID == $0.ledgerID }
    }
}

/// The Coin projection in the account's search index file. Implemented by `SearchIndexStore`; faked in
/// `HaloTestSupport`. Throws `.storage(.unavailable)` while the file can't be opened (locked phone).
public protocol CoinIndexPort: Sendable {
    /// Every ledger the index has a genesis for, in `rooms` (all rooms when nil), by room then ledger ID.
    func coinLedgers(in rooms: Set<RoomID>?) async throws(HaloError) -> [CoinIndexedLedger]
    /// One ledger, or nil when the index has no genesis for it.
    func coinLedger(_ ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinIndexedLedger?
}

/// The projection with everything of a sender whose identity changed marked unproven. Asked at each read instead of being stored: an
/// accepted change counts at once.
public struct ProvenCoinIndex: CoinIndexPort {
    private let index: any CoinIndexPort
    private let identities: any IdentityChangePort

    public init(_ index: any CoinIndexPort, identities: any IdentityChangePort) {
        self.index = index
        self.identities = identities
    }

    public func coinLedgers(in rooms: Set<RoomID>?) async throws(HaloError) -> [CoinIndexedLedger] {
        try await checked(try await index.coinLedgers(in: rooms))
    }

    public func coinLedger(_ ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinIndexedLedger? {
        try await checked([try await index.coinLedger(ledger, in: room)].compactMap { $0 }).first
    }

    private func checked(_ ledgers: [CoinIndexedLedger]) async throws(HaloError) -> [CoinIndexedLedger] {
        guard !ledgers.isEmpty else { return [] }
        let changed = try await identities.unaccepted(in: Set(ledgers.map(\.room)))
        guard !changed.isEmpty else { return ledgers }
        func check(_ event: CoinEvent) -> CoinEvent { changed.contains(event.sender) ? event.unproven() : event }
        return ledgers.map { CoinIndexedLedger(genesis: check($0.genesis), events: $0.events.map(check)) }
    }
}

/// Brings one ledger's rows in line with the server. Implemented by `SearchIndexer`, the index's only writer.
public protocol CoinIndexRepairPort: Sendable {
    /// Throws when the server can't be asked (offline): nothing changes then.
    func repairCoin(ledger: EventID, in room: RoomID) async throws(HaloError)
}

/// The projection's write rules as a value: the in-memory fake uses it directly, and `SearchIndexStore` implements the
/// same rules in SQL against the same tests. Rows without a ledger (an undecryptable event with no relation) are not kept.
public struct CoinProjection: Sendable, Equatable {
    public private(set) var rows: [RoomID: [EventID: CoinEvent]] = [:]

    public init() {}

    /// A Coin event from a lane: a decrypted row is never replaced by an undecryptable copy; a redacted copy replaces any other.
    public mutating func apply(_ event: CoinEvent) {
        guard event.ledgerID != nil else { return }
        if let old = rows[event.room]?[event.eventID], !CoinEvent.preferred(event, over: old) { return }
        rows[event.room, default: [:]][event.eventID] = event
    }

    /// The event was redacted: its row keeps sender, type and relation and loses its content. A redacted genesis removes the ledger.
    public mutating func redact(_ id: EventID, in room: RoomID) {
        guard let old = rows[room]?[id] else { return }
        let redacted = CoinEvent(eventID: old.eventID, room: old.room, sender: old.sender, senderDevice: old.senderDevice,
                                 timestamp: old.timestamp, type: old.type, relatesTo: old.relatesTo, payload: .redacted, isProven: old.isProven)
        if redacted.ledgerID == nil { rows[room]?[id] = nil } else { rows[room]?[id] = redacted }
    }

    /// A ledger read from the server: its events are applied; a row the server no longer relates (and doesn't list as missing) is
    /// redacted, unless the read was truncated.
    public mutating func replace(ledger: EventID, in room: RoomID, with read: CoinLedgerRead) {
        if let genesis = read.genesis { apply(genesis) }
        for event in read.events where event.relatesTo == ledger { apply(event) }
        guard !read.truncated else { return }
        let listed = Set(read.events.map(\.eventID)).union(read.missing)
        for (id, row) in rows[room] ?? [:] where row.relatesTo == ledger && !listed.contains(id) && row.payload != .redacted {
            redact(id, in: room)
        }
    }

    public mutating func remove(room: RoomID) { rows[room] = nil }

    /// Every ledger with a readable genesis, by room then ledger ID.
    public func ledgers(in rooms: Set<RoomID>?) -> [CoinIndexedLedger] {
        var result: [CoinIndexedLedger] = []
        for (room, events) in rows where rooms?.contains(room) ?? true {
            for genesis in events.values where genesis.relatesTo == nil && genesis.ledgerID == genesis.eventID {
                let related = events.values.filter { $0.relatesTo == genesis.eventID }
                    .sorted { Array($0.eventID.rawValue.utf8).lexicographicallyPrecedes(Array($1.eventID.rawValue.utf8)) }
                result.append(CoinIndexedLedger(genesis: genesis, events: related))
            }
        }
        return result.sorted { lhs, rhs in
            if lhs.room != rhs.room { return Array(lhs.room.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.room.rawValue.utf8)) }
            return Array(lhs.ledgerID.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.ledgerID.rawValue.utf8))
        }
    }
}
