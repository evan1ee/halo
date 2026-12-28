import Foundation
import HaloFoundation

/// One card as the Card Collection lists it: where it lives and its reduced state. Derived from
/// room events every time; never stored as truth.
public struct CollectedCard: Sendable, Equatable, Identifiable {
    public let room: RoomID
    public let state: CardModule.State
    public var id: EventID { state.rootEventID }

    public init(room: RoomID, state: CardModule.State) {
        self.room = room
        self.state = state
    }

    /// The newest moment something happened to it: issue or its last step.
    public var lastActivity: Int64 { state.lastChange?.timestamp ?? state.issuedAt }
}

/// The card events of one root as the cross-room index returns them (`CardIndexPort`): the root and every operation the
/// index has for it, in any order.
public struct IndexedCardEvents: Sendable, Equatable {
    public let room: RoomID
    public let root: InteractiveEvent
    public let operations: [InteractiveEvent]

    public init(room: RoomID, root: InteractiveEvent, operations: [InteractiveEvent]) {
        self.room = room
        self.root = root
        self.operations = operations
    }

    /// The IDs of the steps that count: what a resync compares with the server. A doubtful one is left out, so it is read again and
    /// counts once its device was signed.
    public var countedSteps: Set<EventID> { Set(operations.filter(\.origin.counts).map(\.eventID)) }

    /// The reduced card; nil when the root isn't a valid card or its sender can't be told.
    public var card: CollectedCard? {
        CardModule.state(of: root, in: operations).map { CollectedCard(room: room, state: $0) }
    }
}

/// How the Card Collection arranges cards. Pure.
public enum CardCollection {
    /// Which side of the cards the collection shows.
    public enum Side: String, Sendable, CaseIterable, Identifiable {
        /// Cards given to me: my wallet.
        case received
        /// Cards I gave: what I promised.
        case sent
        public var id: String { rawValue }
    }

    /// Where a card belongs for one person. Every card has exactly one place.
    public enum Group: String, Sendable, CaseIterable, Identifiable {
        /// I have to accept or decline, fulfil, or confirm.
        case waitingForMe
        /// Accepted and not redeemed yet.
        case ready
        /// The other person has the next step.
        case waitingForOther
        case used
        case expired
        /// Declined or withdrawn.
        case closed
        public var id: String { rawValue }
    }

    /// What the collection lists: the cards still in play, or one kind of finished card.
    public enum Filter: String, Sendable, CaseIterable, Identifiable {
        case current, used, expired, closed
        public var id: String { rawValue }

        public var groups: [Group] {
            switch self {
            case .current: [.waitingForMe, .ready, .waitingForOther]
            case .used: [.used]
            case .expired: [.expired]
            case .closed: [.closed]
            }
        }
    }

    public struct Section: Sendable, Equatable, Identifiable {
        public let group: Group
        public let cards: [CollectedCard]
        public var id: Group { group }
    }

    /// The place of `card` for `me` at `now` (milliseconds).
    public static func group(of card: CollectedCard, me: UserID, at now: Int64) -> Group {
        // Withdrawing and redeeming are choices, not answers someone waits for.
        if card.state.allowedOperations(for: me, at: now).contains(where: { $0 != .cancel && $0 != .redeem }) { return .waitingForMe }
        return switch card.state.status(at: now) {
        case .accepted: .ready
        case .issued, .redeemed, .fulfilled: .waitingForOther
        case .completed: .used
        case .expired: .expired
        case .rejected, .cancelled: .closed
        }
    }

    /// The cards of `side` in the groups of `filter`, empty groups left out; newest activity first (ties by root event ID, so
    /// the order is stable).
    public static func sections(_ cards: [CollectedCard], side: Side, filter: Filter, me: UserID, at now: Int64) -> [Section] {
        let grouped = Dictionary(grouping: cards.filter { side == .received ? $0.state.recipient == me : $0.state.issuer == me }) {
            group(of: $0, me: me, at: now)
        }
        return filter.groups.compactMap { group in
            guard let found = grouped[group] else { return nil }
            return Section(group: group, cards: found.sorted { lhs, rhs in
                lhs.lastActivity != rhs.lastActivity ? lhs.lastActivity > rhs.lastActivity : lhs.id.rawValue < rhs.id.rawValue
            })
        }
    }

    /// How many cards wait for `me`, given or received.
    public static func waitingCount(_ cards: [CollectedCard], me: UserID, at now: Int64) -> Int {
        cards.count { group(of: $0, me: me, at: now) == .waitingForMe }
    }

    /// Newest activity timestamp (ms) among cards currently waiting for `me`, or `nil` when none waits.
    public static func waitingLatestActivity(_ cards: [CollectedCard], me: UserID, at now: Int64) -> Int64? {
        cards.filter { group(of: $0, me: me, at: now) == .waitingForMe }.map(\.lastActivity).max()
    }
}
