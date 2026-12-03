import Foundation
import HaloDomain
import HaloFoundation

/// Halo Cards (ADR-0030, docs/features/CARDS.md): sends new cards and lifecycle steps into a card's room through the SDK's
/// send queue, and builds the cross-room Card Collection from the derived index by reducing each card with `CardModule`.
///
/// Before sending, a step is checked against the card's current state as this device knows it (`allowedOperations`): that only
/// avoids sending pointless events. The rule that counts is applied by every reader (`CardModule.apply`), because a client-side
/// check can't stop another client (PROTOCOL §8).
public actor CardCoordinator {
    public struct PendingStep: Sendable, Equatable {
        public let opID: String
        public let root: EventID
        public let op: CardModule.Op
        public internal(set) var failure: HaloError?
    }

    /// A page of the collection: the cards and where the next page starts (nil at the end).
    public struct Page: Sendable, Equatable {
        public let cards: [CollectedCard]
        public let next: CardIndexCursor?
    }

    public static let pageSize = 100

    private let sender: any InteractiveSendPort
    private let index: any CardIndexPort
    private let repairer: (any CardIndexRepairPort)?
    private let makeOpID: @Sendable () -> String
    private let now: @Sendable () -> Date
    private var pending: [String: PendingStep] = [:]
    /// The step event IDs the index held for each root at the last load: what a resync compares with the server.
    private var indexedSteps: [EventID: Set<EventID>] = [:]
    /// When each root was last brought in line with the server (milliseconds).
    private var resyncedAt: [EventID: Int64] = [:]
    private var isResyncing = false

    public init(sender: any InteractiveSendPort, index: any CardIndexPort, repairer: (any CardIndexRepairPort)? = nil,
                makeOpID: @escaping @Sendable () -> String = { UUID().uuidString.lowercased() },
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.sender = sender
        self.index = index
        self.repairer = repairer
        self.makeOpID = makeOpID
        self.now = now
    }

    /// Milliseconds since 1970 now: the time expiry is judged at.
    public var nowMilliseconds: Int64 { Int64((now().timeIntervalSince1970 * 1000).rounded()) }

    // MARK: Issuing

    /// What the designer collects (CARDS FR-C1).
    public struct Draft: Sendable, Equatable {
        public var template: String
        public var category: CardModule.Category
        public var title: String
        public var description: String
        public var art: CardModule.Art
        public var recipient: UserID
        public var recipientName: String
        /// The exact moment it stops being usable.
        public var expiresAt: Date?

        public init(template: String, category: CardModule.Category, title: String, description: String, art: CardModule.Art,
                    recipient: UserID, recipientName: String, expiresAt: Date?) {
            self.template = template
            self.category = category
            self.title = title
            self.description = description
            self.art = art
            self.recipient = recipient
            self.recipientName = recipientName
            self.expiresAt = expiresAt
        }
    }

    /// The root `draft` would send, validated; the designer previews from it.
    public func root(for draft: Draft, issuer: UserID) throws(HaloError) -> CardModule.Root {
        guard draft.recipient != issuer else { throw .invalidInput("CARD_SELF") }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
        let expiresAt = draft.expiresAt.map { Int64(($0.timeIntervalSince1970 * 1000).rounded()) }
        if let expiresAt, expiresAt <= nowMilliseconds { throw .invalidInput("CARD_EXPIRED") }
        return CardModule.Root(cardID: makeOpID(), template: draft.template, category: draft.category, title: title,
                               description: description.isEmpty ? nil : description, art: draft.art, recipient: draft.recipient,
                               expiresAt: expiresAt)
    }

    /// Sends a new card into `room`; returns once it is queued.
    public func issue(_ draft: Draft, issuer: UserID, in room: RoomID) async throws(HaloError) {
        let root = try root(for: draft, issuer: issuer)
        try await sender.send(try CardModule.outgoingRoot(root, recipientName: draft.recipientName), to: room)
    }

    // MARK: Steps

    /// Sends `op` on `card` as `me`. Throws `.invalidInput("CARD_NOT_ALLOWED")` when this device already knows the step can't
    /// apply, and `.invalidInput("CARD_STEP_PENDING")` while another step of the same card is still sending.
    public func perform(_ op: CardModule.Op, on card: CardModule.State, in room: RoomID, as me: UserID, note: String? = nil) async throws(HaloError) {
        guard card.allowedOperations(for: me, at: nowMilliseconds).contains(op) else { throw .invalidInput("CARD_NOT_ALLOWED") }
        guard !pending.values.contains(where: { $0.root == card.rootEventID && $0.failure == nil }) else {
            throw .invalidInput("CARD_STEP_PENDING")
        }
        let counterpart = me == card.issuer ? card.recipient : card.issuer
        let opID = makeOpID()
        let message = try CardModule.outgoingOperation(op, title: card.root.title, note: note, counterpart: counterpart,
                                                       rootEvent: card.rootEventID, opID: opID)
        // A failed earlier attempt of this card is replaced by the new one.
        pending = pending.filter { $0.value.root != card.rootEventID }
        pending[opID] = PendingStep(opID: opID, root: card.rootEventID, op: op)
        do {
            try await sender.send(message, to: room)
        } catch {
            pending[opID]?.failure = error
            throw error
        }
    }

    /// The step of `root` that is sending (or failed) and not yet seen in the room.
    public func pendingStep(for root: EventID) -> PendingStep? {
        pending.values.first { $0.root == root }
    }

    /// Forgets steps whose event is now known (by `op_id`). Call with every snapshot or collection load.
    public func reconcile(with events: [InteractiveEvent]) {
        guard !pending.isEmpty else { return }
        for event in events { if let opID = event.envelope.opID { pending.removeValue(forKey: opID) } }
    }

    public func discardFailure(for root: EventID) {
        pending = pending.filter { $0.value.root != root || $0.value.failure == nil }
    }

    // MARK: Collection

    /// One page of every card `me` gave or received, reduced (cards whose root isn't valid are left out).
    public func page(for me: UserID, after cursor: CardIndexCursor?, limit: Int = pageSize) async throws(HaloError) -> Page {
        let found = try await index.cards(involving: me, after: cursor, limit: limit)
        reconcile(with: found.flatMap(\.operations))
        remember(found)
        return Page(cards: found.compactMap(\.card), next: found.count < limit ? nil : found.last?.cursor)
    }

    /// Every card of `me`, page after page, up to `maximum` roots.
    public func collection(for me: UserID, maximum: Int = 2_000) async throws(HaloError) -> [CollectedCard] {
        var cards: [CollectedCard] = [], cursor: CardIndexCursor?, read = 0
        repeat {
            let page = try await page(for: me, after: cursor)
            cards += page.cards
            read += Self.pageSize
            cursor = page.next
        } while cursor != nil && read < maximum
        return cards
    }

    /// The card at `root` as the index knows it now.
    public func card(room: RoomID, root: EventID) async throws(HaloError) -> CollectedCard? {
        guard let found = try await index.card(room: room, root: root) else { return nil }
        reconcile(with: found.operations)
        remember([found])
        return found.card
    }

    private func remember(_ found: [IndexedCardEvents]) {
        for card in found { indexedSteps[card.root.eventID] = Set(card.operations.map(\.eventID)) }
    }

    // MARK: Resync (ADR-0030)

    /// How long a card counts as in line with the server after a resync.
    public static let resyncInterval: Int64 = 10 * 60_000
    /// At most this many cards are compared with the server per pass (one request each, plus a read per missing step).
    public static let resyncLimit = 25

    /// Compares the steps the index has for `cards` with the server's list of each root's steps and repairs the index (a sync gap
    /// made only of steps, a write lost to a crash, a redaction missed offline). Only cards that can still change (not completed,
    /// declined or withdrawn), most recent first, each at most once per `resyncInterval` unless `force`. Returns whether the index
    /// changed; the indexer then also announces the write. Best-effort: offline, nothing changes and the next load tries again.
    @discardableResult
    public func resync(_ cards: [CollectedCard], force: Bool = false) async -> Bool {
        // One pass at a time: loads come with every index write, and a pass writes the index.
        guard let repairer, !isResyncing else { return false }
        isResyncing = true
        defer { isResyncing = false }
        let now = nowMilliseconds
        let due = cards
            .filter { force || !$0.state.phase.isFinal }
            .filter { force || now - (resyncedAt[$0.id] ?? .min / 2) >= Self.resyncInterval }
            .sorted { $0.lastActivity > $1.lastActivity }
            .prefix(Self.resyncLimit)
        guard !due.isEmpty else { return false }
        let requests = due.map { CardResyncRequest(room: $0.room, root: $0.id, indexedSteps: indexedSteps[$0.id] ?? []) }
        guard let changed = try? await repairer.repair(requests) else { return false }  // best-effort: offline or locked; the next load asks again
        for card in due { resyncedAt[card.id] = now }
        return !changed.isEmpty
    }

    // MARK: Reminders

    /// When to remind `me` about received, still-available cards that expire: a day before expiry, or an hour before when less than
    /// a day was left at acceptance; none when less than an hour was. The time depends only on the card's events, never on when the
    /// collection loads, so loading again replaces the reminder with the same one instead of firing it again. Keyed by root event ID.
    public nonisolated static func expiryReminders(_ cards: [CollectedCard], me: UserID, at now: Int64) -> [CardReminderRequest] {
        let day: Int64 = 86_400_000, hour: Int64 = 3_600_000
        return cards.compactMap { card in
            guard card.state.recipient == me, card.state.status(at: now) == .accepted, let expiresAt = card.state.root.expiresAt
            else { return nil }
            let accepted = card.state.history.last { $0.op == .accept }?.timestamp ?? card.state.issuedAt
            let fire = [expiresAt - day, expiresAt - hour].first { $0 >= accepted }
            guard let fire else { return nil }
            return CardReminderRequest(identifier: "card-expiry:" + card.state.rootEventID.rawValue, room: card.room, title: card.state.root.title,
                                fireAt: Date(timeIntervalSince1970: Double(fire) / 1000),
                                expiresAt: Date(timeIntervalSince1970: Double(expiresAt) / 1000))
        }
    }
}
