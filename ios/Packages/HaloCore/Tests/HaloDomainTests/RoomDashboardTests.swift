import Foundation
import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("Room dashboard")
struct RoomDashboardTests {
    private let room = try! RoomID("!r:x.org")  // swiftlint:disable:this force_try
    private let me = try! UserID("@me:x.org")  // swiftlint:disable:this force_try
    private let bob = try! UserID("@bob:x.org")  // swiftlint:disable:this force_try
    private let now = Date(timeIntervalSince1970: 1_000)

    private func event(_ id: String, by sender: UserID, at time: Int64, _ message: OutgoingInteractive) throws -> InteractiveEvent {
        var content: [String: Any] = [InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: message.payload)]
        if let root = message.relatesTo { content["m.relates_to"] = ["rel_type": "m.reference", "event_id": root.rawValue] }
        let type = message.role == .update ? InteractiveCodec.updateEventType : "m.room.message"
        if type == "m.room.message" { content["msgtype"] = "m.text"; content["body"] = message.body }
        return InteractiveEvent(eventID: try EventID("$" + id), sender: sender, timestamp: time, envelope: try #require(InteractiveCodec.decode(type: type, content: content)))
    }

    private struct Check: Encodable { let item: String; let checked: Bool }

    /// A to-do list by `me`; items are `(text, due)`, `ticked` by position.
    private func list(_ id: String, at time: Int64, _ items: [(String, String?)], ticked: Set<Int> = []) throws -> IndexedCardEvents {
        let rows = items.enumerated().map { ListModule.RootItem(id: "item0\($0.offset)", text: $0.element.0, due: $0.element.1) }
        let root = try event(id, by: me, at: time, try ListModule.outgoingRoot(.init(title: id, mode: .todo, items: rows)))
        let ticks = try ticked.sorted().map { index in
            try event("\(id)-tick\(index)", by: bob, at: time + 1, try ListModule.outgoingOperation(
                .check, data: Check(item: "item0\(index)", checked: true), root: root.eventID, opID: "\(id)-\(index)"))
        }
        return IndexedCardEvents(room: room, root: root, operations: ticks)
    }

    private func ledger(_ id: String, at time: Int64, expense: LedgerModule.Expense? = nil,
                        settlement: LedgerModule.Settlement? = nil) throws -> IndexedCardEvents {
        let root = try event(id, by: me, at: time, try LedgerModule.outgoingRoot(.init(title: id, currency: "EUR")))
        var steps: [InteractiveEvent] = []
        if let expense {
            steps.append(try event("\(id)-e", by: me, at: time + 1, try LedgerModule.outgoingExpense(expense, root: root.eventID, opID: "\(id)-e")))
        }
        if let settlement {
            steps.append(try event("\(id)-s", by: bob, at: time + 2, try LedgerModule.outgoingSettlement(settlement, root: root.eventID, opID: "\(id)-s")))
        }
        return IndexedCardEvents(room: room, root: root, operations: steps)
    }

    private func card(_ id: String, from issuer: UserID, to recipient: UserID, at time: Int64, expiresAt: Int64? = nil,
                      _ steps: (CardModule.Op, UserID)...) throws -> CollectedCard {
        let root = CardModule.Root(cardID: "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", template: "custom", category: .gift, title: id, description: nil,
                                   art: .init(template: "sunrise"), recipient: recipient, expiresAt: expiresAt)
        let first = try event(id, by: issuer, at: time, try CardModule.outgoingRoot(root, recipientName: "x"))
        let operations = try steps.enumerated().map { index, step in
            try event("\(id)-\(index)", by: step.1, at: time + Int64(index) + 1, try CardModule.outgoingOperation(
                step.0, title: id, note: nil, counterpart: step.1 == issuer ? recipient : issuer, rootEvent: first.eventID, opID: "\(id)-\(index)"))
        }
        return try #require(IndexedCardEvents(room: room, root: first, operations: operations).card)
    }

    private func poll(_ id: String, at time: Double, voted: Bool = false, ended: Bool = false) throws -> RoomPoll {
        RoomPoll(id: try EventID("$" + id), senderName: "Bob", timestamp: Date(timeIntervalSince1970: time), details: PollDetails(
            question: id, options: [PollOption(id: "a", text: "A", votes: voted ? 1 : 0, selectedByMe: voted), PollOption(id: "b", text: "B")], ended: ended))
    }

    private func dashboard(lists: [IndexedCardEvents] = [], cards: [CollectedCard] = [], polls: [RoomPoll] = [], badges: HaloBadgeGrants? = nil) -> RoomDashboard {
        RoomDashboard(lists: ListCollection.entries(lists), cards: cards, polls: polls, badges: badges, me: me, now: now)
    }

    @Test("lists: finished ones leave, the soonest due comes first, then the last changed")
    func lists() throws {
        let found = dashboard(lists: [
            try list("done", at: 1, [("a", nil)], ticked: [0]),
            try list("old", at: 2, [("a", nil), ("b", nil)]),
            try list("new", at: 3, [("a", nil)]),
            try list("later", at: 4, [("a", "2027-01-05")]),
            try list("soon", at: 1, [("a", "2027-01-01"), ("b", "2027-01-02"), ("c", nil)], ticked: [0]),
        ])
        #expect(found.lists.map(\.title) == ["soon", "later", "new", "old"])
        #expect(found.lists.first.map { [$0.openCount, $0.totalCount] } == [2, 3])
        #expect(found.lists.first?.due == DueDay(wire: "2027-01-02"), "a ticked item's date doesn't count")
        #expect(found.openTodoCount == 6 && found.highlights == [.init(kind: .todos, count: 6)] && !found.needsMe)
    }

    @Test("expenses: a settled ledger leaves, an unused one stays")
    func expenses() throws {
        let dinner = LedgerModule.Expense(id: "dinner", payer: me.rawValue, amountMinor: 1_000, description: "Dinner", split: .equal(between: [me.rawValue, bob.rawValue]))
        let found = dashboard(lists: [
            try ledger("open", at: 3, expense: dinner),
            try ledger("settled", at: 2, expense: dinner, settlement: .init(id: "paidup", from: bob.rawValue, to: me.rawValue, amountMinor: 500)),
            try ledger("unused", at: 1),
        ])
        #expect(found.expenses.map(\.title) == ["open", "unused"])
        #expect(found.expenses.map(\.standing) == [.owed(500), .settled])
        #expect(found.expenses.map(\.isEmpty) == [false, true] && found.expenses.first?.totalMinor == 1_000)
    }

    @Test("polls: ended ones leave, the ones without my vote come first")
    func polls() throws {
        let found = dashboard(polls: [try poll("voted", at: 4, voted: true), try poll("ended", at: 3, ended: true), try poll("new", at: 2), try poll("old", at: 1)])
        #expect(found.polls.map(\.details.question) == ["new", "old", "voted"])
        #expect(found.highlights == [.init(kind: .polls, count: 3)] && found.needsMe)
        #expect(!dashboard(polls: [try poll("voted", at: 4, voted: true)]).needsMe)
    }

    @Test("cards: only those in play, whoever has to act; an expired one leaves at its time")
    func cards() throws {
        let found = dashboard(cards: [
            try card("sent", from: me, to: bob, at: 5),
            try card("ready", from: bob, to: me, at: 4, (.accept, me)),
            try card("offered", from: bob, to: me, at: 3),
            try card("declined", from: bob, to: me, at: 2, (.reject, me)),
            try card("expired", from: bob, to: me, at: 1, expiresAt: 999_999),
        ])
        #expect(found.cards.map(\.title) == ["offered", "ready", "sent"])
        #expect(found.cards.map(\.group) == [.waitingForMe, .ready, .waitingForOther])
        #expect(found.cards.map(\.counterpart) == [bob, bob, bob] && found.cards.map(\.isFromMe) == [false, false, true])
        #expect(found.needsMe && found.highlights == [.init(kind: .cards, count: 3)])
    }

    @Test("an empty chat has nothing to show")
    func empty() {
        #expect(dashboard().isEmpty && dashboard().highlights.isEmpty && !dashboard().needsMe)
        #expect(dashboard(badges: HaloBadgeGrants(visible: [], members: [me])).isEmpty)
    }
}
