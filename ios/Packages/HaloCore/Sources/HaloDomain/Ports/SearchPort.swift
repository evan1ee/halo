import Foundation
import HaloFoundation

/// One message found by search.
public struct MessageSearchHit: Sendable, Equatable, Identifiable {
    public let roomID: RoomID
    public let eventID: EventID
    public let threadRoot: EventID?
    public let senderID: String
    public let senderName: String?
    public let body: String
    public let timestamp: Date
    public let kind: SearchKind
    public let attachment: SearchAttachment?
    /// What a voice message says, as this device understood it, when that is what the query found. Not the sender's own text.
    public let transcript: String?

    public var id: String { "\(roomID.rawValue)::\(eventID.rawValue)" }

    public init(
        roomID: RoomID, eventID: EventID, threadRoot: EventID? = nil, senderID: String, senderName: String?,
        body: String, timestamp: Date, kind: SearchKind = .message, attachment: SearchAttachment? = nil,
        transcript: String? = nil
    ) {
        self.roomID = roomID
        self.eventID = eventID
        self.threadRoot = threadRoot
        self.senderID = senderID
        self.senderName = senderName
        self.body = body
        self.timestamp = timestamp
        self.kind = kind
        self.attachment = attachment
        self.transcript = transcript
    }
}

/// A voice message in which words of a query are said.
public struct SpokenMatch: Sendable, Equatable {
    public let room: RoomID
    public let event: EventID
    public let transcript: String
    /// The words of the query that aren't said, as `SearchTokeniser.matchExpression` writes them: the message has to answer them
    /// otherwise, by its sender's name for example. `nil` when all are said.
    public let rest: String?

    public init(room: RoomID, event: EventID, transcript: String, rest: String? = nil) {
        self.room = room
        self.event = event
        self.transcript = transcript
        self.rest = rest
    }
}

/// One page of results, newest first.
public struct SearchPage: Sendable, Equatable {
    public let hits: [MessageSearchHit]
    /// Where the next page begins; `nil` at the end.
    public let next: SearchCursor?

    public init(hits: [MessageSearchHit], next: SearchCursor?) {
        self.hits = hits
        self.next = next
    }
}

/// Searches the messages of all rooms on this device. A call answers exactly the query it was given,
/// so a late answer can't be taken for another query's. Cancelling the task cancels the search (`.cancelled`).
public protocol SearchPort: Sendable {
    /// `query.text` without a searchable word gives an empty page. Throws `.storage(.unavailable)` while the index can't be read.
    func search(_ query: SearchQuery, after cursor: SearchCursor?) async throws(HaloError) -> SearchPage

    /// Immediate results from the local on-device index without waiting on remote server verification.
    func searchLocal(_ query: SearchQuery, after cursor: SearchCursor?) async throws(HaloError) -> SearchPage

    /// Re-checks `hits` against the remote server in the background when due, updating the index and returning hits whose state changed (`.edited` or `.gone`), keyed by `MessageSearchHit.id`.
    func recheck(_ hits: [MessageSearchHit]) async throws(HaloError) -> [String: SearchRecheck]
}

extension SearchPort {
    public func searchLocal(_ query: SearchQuery, after cursor: SearchCursor?) async throws(HaloError) -> SearchPage {
        try await search(query, after: cursor)
    }

    public func recheck(_ hits: [MessageSearchHit]) async throws(HaloError) -> [String: SearchRecheck] {
        [:]
    }
}

/// Halo's own full-text index of one account (docs/ARCHITECTURE_RATIONALE.md, ADR-0024). Implemented by `HaloPersistence`; derived data, never truth.
public protocol LocalSearchIndexPort: Sendable {
    /// Applies writes in order; each is all or nothing, except that a removed room goes in steps. While the index can't be opened (locked phone) they are kept encrypted and applied later.
    func apply(_ operations: [SearchIndexOperation]) async throws(HaloError)

    /// Rows matching `match` (from `SearchTokeniser.matchExpression`), newest first, at most `limit`, after `cursor`, without `excluding` senders.
    /// `spoken` messages are found too, by the same filters: the index itself never holds what they say (ADR-0046).
    func hits(match: String, spoken: [SpokenMatch], room: RoomID?, kinds: Set<SearchKind>, excluding: Set<UserID>, after cursor: SearchCursor?, limit: Int) async throws(HaloError) -> [SearchIndexHit]

    /// The SDK's answer about shown rows.
    func record(_ rechecks: [(room: RoomID, event: EventID, result: SearchRecheck)]) async throws(HaloError)

    /// What to read next among `rooms` (most recent first): rooms to check, gaps, due keys, then history. At most `limit`.
    func nextWork(rooms: [RoomID], limit: Int) async throws(HaloError) -> [SearchHistoryWork]

    /// Which of `events` the index knows (searchable, without a key, or nothing to search).
    func known(_ events: [EventID], in room: RoomID) async throws(HaloError) -> Set<EventID>

    /// Of the rooms read before, those without a message of the given time: what the SDK has as their newest never got here.
    func lacking(_ newest: [RoomID: Date]) async throws(HaloError) -> Set<RoomID>

    func coverage() async throws(HaloError) -> [RoomID: RoomSearchCoverage]
    func statistics() async throws(HaloError) -> SearchIndexStatistics
    /// Rooms with anything in the index.
    func indexedRooms() async throws(HaloError) -> Set<RoomID>
    /// Makes every message without a key due now (a key backup was connected).
    func retryUndecryptableNow() async throws(HaloError)
    /// Empties the index; reading starts again.
    func clear() async throws(HaloError)
}

extension LocalSearchIndexPort {
    public func hits(match: String, room: RoomID?, kinds: Set<SearchKind>, excluding: Set<UserID>, after cursor: SearchCursor?, limit: Int) async throws(HaloError) -> [SearchIndexHit] {
        try await hits(match: match, spoken: [], room: room, kinds: kinds, excluding: excluding, after: cursor, limit: limit)
    }
}

/// One account's on-device index file as the search lifecycle manages it: opened at sign-in, closed
/// while the phone is locked (the file is unreadable then), deleted at sign-out.
public protocol AccountSearchIndexPort: LocalSearchIndexPort {
    /// Opens the file (again), so the next query doesn't pay for it.
    func resume() async
    /// Closes the file before the phone locks; history read meanwhile for `rooms` waits in the encrypted holding file.
    func suspend(rooms: [RoomID]) async
    /// Deletes the file and everything kept for it.
    func destroy()
}

/// Reads decrypted messages for the index. Implemented by `HaloMatrixAdapter`.
public protocol MessageIndexSourcePort: Sendable {
    /// What each sync response brings, from now on. One subscriber.
    func batches() -> AsyncStream<SearchLiveBatch>
    /// Rooms to listen to (joined rooms, most recent first). The list may be incomplete: rooms already followed stay followed until left.
    /// Returns the rooms it began to listen to now: what sync brought for them before went unheard.
    @discardableResult
    func follow(_ rooms: [RoomID]) async -> Set<RoomID>
    /// The joined rooms this device knows; `nil` when that can't be said. Unlike a room list still loading, never only a part of them.
    func joinedRooms() async -> Set<RoomID>?
    /// Listens to every joined room known on this device, before the room list is there.
    func followKnownRooms() async
    /// When the newest message of each joined room was sent, as this device's store has it, without asking the server. Rooms whose
    /// newest event isn't a message the index would hold are left out.
    func newestMessageTimes() async -> [RoomID: Date]
    /// Rooms that hold a Coin ledger: they also get listeners for intents, settlements and checkpoints.
    func followCoin(_ rooms: Set<RoomID>) async
    /// The room's newest event, from the server; `nil` when the room has none this user may see.
    func newestEvent(in room: RoomID) async throws(HaloError) -> EventID?
    /// The messages among the room's newest `limit` events, newest first; deleted ones, edits and answers to polls left out.
    func recentMessages(in room: RoomID, limit: Int) async throws(HaloError) -> [SearchRecentMessage]
    /// The IDs of the events related to `event` with `m.reference` (a card's steps), as the server has them now:
    /// redacted ones are left out. At most a few hundred.
    func references(to event: EventID, in room: RoomID) async throws(HaloError) -> [EventID]
    /// `event` and up to `pages` pages of what came before it, decrypted as far as keys allow.
    func history(in room: RoomID, from event: EventID, pages: Int) async throws(HaloError) -> SearchHistorySlice
    /// The message as the SDK or the server has it now.
    func recheck(_ event: EventID, in room: RoomID) async throws(HaloError) -> SearchRecheck
    /// Lets go of what `history` loaded.
    func endBatch() async
    /// Stops listening and lets go of everything (sign-out).
    func stop() async
}
