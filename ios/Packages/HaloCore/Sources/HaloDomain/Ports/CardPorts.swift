import Foundation
import HaloFoundation

/// Queues an Interactive Message into any room through the SDK's send queue, with the same content as
/// `TimelineSession.sendInteractive`: used where no timeline of the room is open (the Card Collection). Encrypted rooms stay
/// encrypted; the message survives a restart and is retried while offline. Implemented by `MatrixInteractiveSendPort`.
public protocol InteractiveSendPort: Sendable {
    /// Returns once queued. Throws `.notFound` when the room isn't known or joined.
    func send(_ message: OutgoingInteractive, to room: RoomID) async throws(HaloError)
}

/// Where the collection continues: the root's `origin_server_ts` and event ID of the last card of the previous page.
public struct CardIndexCursor: Sendable, Equatable, Codable {
    public let timestamp: Int64
    public let event: EventID
    public init(timestamp: Int64, event: EventID) {
        self.timestamp = timestamp
        self.event = event
    }
}

/// The cross-room card index (docs/ARCHITECTURE_RATIONALE.md, ADR-0030): card events the search lanes read, kept as derived rows in the
/// account's search index file. Never a source of truth: the caller reduces with `CardModule` each time.
/// Implemented by `SearchIndexStore`; faked in `HaloTestSupport`.
public protocol CardIndexPort: Sendable {
    /// Cards whose issuer or recipient is `user`, with every operation the index has for each, newest root first, at most
    /// `limit` roots, after `cursor`. Throws `.storage(.unavailable)` while the file can't be opened (locked phone).
    func cards(involving user: UserID, after cursor: CardIndexCursor?, limit: Int) async throws(HaloError) -> [IndexedCardEvents]

    /// One card by its root, with its operations; nil when the index doesn't have the root.
    func card(room: RoomID, root: EventID) async throws(HaloError) -> IndexedCardEvents?
}

/// Lists and ledgers from every chat, read from the same derived rows as the cards.
public protocol ListIndexPort: Sendable {
    /// List and ledger roots with every operation the index has for each, newest root first, at most `limit` roots.
    /// Throws `.storage(.unavailable)` while the file can't be opened (locked phone).
    func listsAndLedgers(limit: Int) async throws(HaloError) -> [IndexedCardEvents]
}

/// One card to bring in line with the server: its root and the IDs of the steps the index holds for it.
public struct CardResyncRequest: Sendable, Equatable {
    public let room: RoomID
    public let root: EventID
    public let indexedSteps: Set<EventID>

    public init(room: RoomID, root: EventID, indexedSteps: Set<EventID>) {
        self.room = room
        self.root = root
        self.indexedSteps = indexedSteps
    }
}

/// Repairs the card index from the server: the server's `m.reference` children of a root are every step the
/// card has, whatever sync left out. Steps the index misses are read and indexed through the search lanes' own path; indexed steps
/// the server no longer relates (redacted) are checked and removed. Implemented by the search indexer, the index's only writer.
public protocol CardIndexRepairPort: Sendable {
    /// Returns the rooms whose card rows changed. Throws when the server can't be asked (offline): nothing changes then.
    func repair(_ cards: [CardResyncRequest]) async throws(HaloError) -> Set<RoomID>
}

extension IndexedCardEvents {
    /// Where the next page starts after this card.
    public var cursor: CardIndexCursor { CardIndexCursor(timestamp: root.timestamp, event: root.eventID) }
}

/// Schedules this device's local reminders that cards expire soon. Implemented in `HaloPlatform` over
/// `UNUserNotificationCenter`; replaces every card reminder it scheduled before with `reminders`.
public protocol CardReminderPort: Sendable {
    func replaceReminders(_ reminders: [CardReminderRequest]) async
}

/// One reminder as the platform schedules it.
public struct CardReminderRequest: Sendable, Equatable {
    /// Stable per card (its root event ID), so scheduling again replaces it.
    public let identifier: String
    public let room: RoomID
    public let title: String
    public let fireAt: Date
    public let expiresAt: Date

    public init(identifier: String, room: RoomID, title: String, fireAt: Date, expiresAt: Date) {
        self.identifier = identifier
        self.room = room
        self.title = title
        self.fireAt = fireAt
        self.expiresAt = expiresAt
    }
}
