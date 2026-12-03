import Foundation
import HaloFoundation

/// One card as the Card Collection lists it: where it lives and its reduced state (docs/features/CARDS.md §4). Derived from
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

    /// The reduced card; nil when the root isn't a valid card.
    public var card: CollectedCard? {
        CardModule.state(of: root, in: operations).map { CollectedCard(room: room, state: $0) }
    }
}

/// The tabs of the Card Collection and which cards each shows (CARDS FR-C2). Pure.
public enum CardCollectionTab: String, Sendable, CaseIterable, Identifiable {
    case all, available, pending, used, expired
    public var id: String { rawValue }

    /// Which side of the cards the collection shows.
    public enum Side: String, Sendable, CaseIterable, Identifiable {
        /// Cards given to me: my wallet.
        case received
        /// Cards I gave: what I promised.
        case sent
        public var id: String { rawValue }
    }

    /// Whether `card` belongs on this tab at `now` (milliseconds). "All" shows every card, declined and withdrawn ones too.
    public func contains(_ card: CollectedCard, at now: Int64) -> Bool {
        let status = card.state.status(at: now)
        switch self {
        case .all: return true
        case .available: return status == .accepted
        case .pending: return status == .issued || status == .redeemed || status == .fulfilled
        case .used: return status == .completed
        case .expired: return status == .expired
        }
    }

    /// The cards of `side` for `me`, on this tab, newest activity first (ties by root event ID, so the order is stable).
    public static func cards(_ cards: [CollectedCard], side: Side, tab: CardCollectionTab, me: UserID, at now: Int64) -> [CollectedCard] {
        cards.filter { card in
            (side == .received ? card.state.recipient == me : card.state.issuer == me) && tab.contains(card, at: now)
        }
        .sorted { lhs, rhs in
            lhs.lastActivity != rhs.lastActivity ? lhs.lastActivity > rhs.lastActivity : lhs.id.rawValue < rhs.id.rawValue
        }
    }

    /// How many cards of `side` wait for `me` to act (accept/reject, confirm, or fulfil): the badge on the collection.
    public static func needingAction(_ cards: [CollectedCard], me: UserID, at now: Int64) -> Int {
        cards.filter { !$0.state.allowedOperations(for: me, at: now).filter { $0 != .cancel && $0 != .redeem }.isEmpty }.count
    }
}
