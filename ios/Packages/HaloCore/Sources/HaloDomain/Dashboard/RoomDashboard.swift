import Foundation
import HaloFoundation

/// What is still open in one chat: to-dos, expenses, polls, cards and badges. Derived from the chat's own events each time it is
/// shown and never kept; the Dashboard tab and the pill over the chat read the same one, so they can't disagree.
public struct RoomDashboard: Sendable, Equatable {
    public struct TodoList: Sendable, Equatable, Identifiable {
        public let id: EventID
        public let title: String
        public let openCount: Int
        public let totalCount: Int
        /// The soonest due date among the open items.
        public let due: DueDay?
    }

    public struct Expense: Sendable, Equatable, Identifiable {
        public let id: EventID
        public let title: String
        public let currency: String
        public let totalMinor: Int64
        public let standing: LedgerModule.Standing
        /// Just started: nobody has added anything.
        public let isEmpty: Bool
    }

    public struct Card: Sendable, Equatable, Identifiable {
        public let id: EventID
        public let title: String
        public let group: CardCollection.Group
        public let counterpart: UserID
        public let isFromMe: Bool
        public let expiresAt: Date?
    }

    public struct Badges: Sendable, Equatable {
        /// Awards waiting for the reader's answer, newest first.
        public var waiting: [HaloBadgeGrant] = []
        /// Badges members hold now, and how many of them are the reader's.
        public var held = 0
        public var heldByMe = 0

        public var isEmpty: Bool { waiting.isEmpty && held == 0 }
    }

    /// One count of the pill.
    public struct Highlight: Sendable, Equatable, Identifiable {
        public enum Kind: Sendable, CaseIterable { case todos, expenses, polls, cards, badges }
        public let kind: Kind
        public let count: Int
        public var id: Kind { kind }

        public init(kind: Kind, count: Int) {
            self.kind = kind
            self.count = count
        }
    }

    /// The soonest due first, then the most recently changed.
    public private(set) var lists: [TodoList] = []
    public private(set) var expenses: [Expense] = []
    /// The ones the reader hasn't answered first, then the newest.
    public private(set) var polls: [RoomPoll] = []
    /// By whose turn it is, the reader's first.
    public private(set) var cards: [Card] = []
    public private(set) var badges = Badges()

    public init() {}

    public init(lists entries: [ListCollection.Entry], cards: [CollectedCard], polls: [RoomPoll], badges snapshot: HaloBadgeGrants?,
                me: UserID, now: Date) {
        let open = entries.sorted { ($0.lastActivity, $0.id.rawValue) > ($1.lastActivity, $1.id.rawValue) }.compactMap(Self.list)
        let days = Set(open.compactMap(\.due)).sorted()
        lists = days.flatMap { day in open.filter { $0.due == day } } + open.filter { $0.due == nil }
        expenses = entries.compactMap { Self.expense($0, me: me) }
        let unended = polls.filter { !$0.details.ended }
        self.polls = unended.filter { $0.details.ownSelectedIDs.isEmpty } + unended.filter { !$0.details.ownSelectedIDs.isEmpty }
        let time = Int64((now.timeIntervalSince1970 * 1000).rounded())
        self.cards = CardCollection.Filter.current.groups.flatMap { group in
            cards.filter { CardCollection.group(of: $0, me: me, at: time) == group }
                .sorted { ($0.lastActivity, $0.id.rawValue) > ($1.lastActivity, $1.id.rawValue) }
                .map { Self.card($0, group: group, me: me) }
        }
        if let snapshot { badges = snapshot.badges(for: me) }
    }

    public var openTodoCount: Int { lists.reduce(0) { $0 + $1.openCount } }

    /// The counts that aren't zero, in the order of the tab. Badges people already hold aren't open, so they don't count.
    public var highlights: [Highlight] {
        Highlight.Kind.allCases.compactMap { kind in
            let count = switch kind {
            case .todos: openTodoCount
            case .expenses: expenses.count
            case .polls: polls.count
            case .cards: cards.count
            case .badges: badges.waiting.count
            }
            return count > 0 ? Highlight(kind: kind, count: count) : nil
        }
    }

    /// Something can't go on without the reader: a card or a badge to answer, or a poll without their vote.
    public var needsMe: Bool {
        !badges.waiting.isEmpty || cards.first?.group == .waitingForMe || polls.first?.details.ownSelectedIDs.isEmpty == true
    }

    public var isEmpty: Bool { lists.isEmpty && expenses.isEmpty && polls.isEmpty && cards.isEmpty && badges.isEmpty }

    private static func list(_ entry: ListCollection.Entry) -> TodoList? {
        guard case .list(let state) = entry.object, !state.isDone else { return nil }
        let open = state.items.filter { !$0.isChecked }
        return TodoList(id: entry.id, title: state.title, openCount: open.count, totalCount: state.items.count, due: open.compactMap(\.dueDay).min())
    }

    /// A ledger everyone has settled is finished; one nobody has used yet isn't.
    private static func expense(_ entry: ListCollection.Entry, me: UserID) -> Expense? {
        guard case .ledger(let state) = entry.object else { return nil }
        let standing = LedgerModule.standing(of: me, balances: state.balances), isEmpty = state.entries.isEmpty
        guard isEmpty || standing != .settled else { return nil }
        return Expense(id: entry.id, title: state.title, currency: state.currency, totalMinor: state.totalSpentMinor, standing: standing, isEmpty: isEmpty)
    }

    private static func card(_ card: CollectedCard, group: CardCollection.Group, me: UserID) -> Card {
        let state = card.state, isFromMe = state.issuer == me
        return Card(id: card.id, title: state.root.title, group: group, counterpart: isFromMe ? state.recipient : state.issuer, isFromMe: isFromMe,
                    expiresAt: state.root.expiresAt.map { Date(timeIntervalSince1970: Double($0) / 1000) })
    }
}

/// The badge grants of a chat the reader may see (`HaloBadgeCollection.visible`), and who is in it now.
public struct HaloBadgeGrants: Sendable, Equatable {
    public let visible: [HaloBadgeGrant]
    public let members: Set<UserID>

    public init(visible: [HaloBadgeGrant], members: Set<UserID>) {
        self.visible = visible
        self.members = members
    }

    func badges(for me: UserID) -> RoomDashboard.Badges {
        let held = visible.filter { $0.status == .accepted && members.contains($0.recipient) }
        return RoomDashboard.Badges(waiting: HaloBadgeCollection.pending(for: me, in: visible), held: held.count, heldByMe: held.count { $0.recipient == me })
    }
}
