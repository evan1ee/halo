import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

/// `CardCoordinator` (ADR-0030, CARDS §2–§5) over the fake send port and the fake card index.
@Suite("CardCoordinator (M25)")
struct CardCoordinatorTests {
    // swiftlint:disable force_try
    let room = try! RoomID("!r:x.org")
    let alice = try! UserID("@alice:x.org")
    let bob = try! UserID("@bob:x.org")
    // swiftlint:enable force_try
    /// 1_000 s after 1970, in milliseconds.
    let nowMilliseconds: Int64 = 1_000_000

    func make(sender: FakeInteractiveSendPort = FakeInteractiveSendPort(), index: FakeCardIndex = FakeCardIndex()) -> CardCoordinator {
        let counter = Counter()
        return CardCoordinator(sender: sender, index: index, makeOpID: { "op-00000\(counter.next())" },
                               now: { Date(timeIntervalSince1970: 1_000) })
    }

    final class Counter: Sendable {
        private let value = Mutex(0)
        func next() -> Int { value.withLock { $0 += 1; return $0 } }
    }

    func draft(title: String = "Breakfast in bed", description: String = "Pancakes", recipient: UserID? = nil, expiresAt: Date? = nil) -> CardCoordinator.Draft {
        .init(template: "breakfast_in_bed", category: .experience, title: title, description: description,
              art: .init(template: "sunrise", emoji: "🥞"), recipient: recipient ?? bob, recipientName: "Bob", expiresAt: expiresAt)
    }

    func rootEvent(id: String, at time: Int64, issuer: UserID? = nil, recipient: UserID? = nil, title: String = "Breakfast in bed",
                   expiresAt: Int64? = nil) throws -> InteractiveEvent {
        let root = CardModule.Root(cardID: "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", template: "custom", category: .gift, title: title,
                                   description: nil, art: .init(template: "sunrise"), recipient: recipient ?? bob, expiresAt: expiresAt)
        return InteractiveEvent(eventID: try EventID(id), sender: issuer ?? alice, timestamp: time,
                                envelope: try decode(try CardModule.outgoingRoot(root, recipientName: "Bob")))
    }

    func step(_ op: CardModule.Op, on root: InteractiveEvent, by sender: UserID, at time: Int64, opID: String) throws -> InteractiveEvent {
        let counterpart = sender == alice ? bob : alice
        let message = try CardModule.outgoingOperation(op, title: "Breakfast in bed", note: nil, counterpart: counterpart, rootEvent: root.eventID, opID: opID)
        return InteractiveEvent(eventID: try EventID("$\(opID)"), sender: sender, timestamp: time, envelope: try decode(message))
    }

    func decode(_ message: OutgoingInteractive) throws -> InteractiveEnvelope {
        var content: [String: Any] = ["msgtype": "m.text", "body": message.body]
        content[InteractiveCodec.contentKey] = try JSONSerialization.jsonObject(with: message.payload)
        if let root = message.relatesTo { content["m.relates_to"] = ["rel_type": "m.reference", "event_id": root.rawValue] }
        return try #require(InteractiveCodec.decode(type: "m.room.message", content: content))
    }

    func issued(expiresAt: Int64? = nil) throws -> (state: CardModule.State, root: InteractiveEvent) {
        let root = try rootEvent(id: "$card", at: 500_000, expiresAt: expiresAt)
        return (try #require(CardModule.state(of: root, in: [root])), root)
    }

    // MARK: Issuing

    @Test("issue: a root that mentions the recipient is queued in the room; the title and description are trimmed")
    func issue() async throws {
        let sender = FakeInteractiveSendPort()
        let coordinator = make(sender: sender)
        try await coordinator.issue(draft(title: "  Breakfast in bed \n", description: "  \n"), issuer: alice, in: room)
        let sent = try #require(sender.sent(in: room).first)
        #expect(sent.role == .root && sent.mentions == [bob])
        let root = try #require(CardModule.decodeRoot(try decode(sent)))
        #expect(root.title == "Breakfast in bed" && root.description == nil && root.cardID == "op-000001")
    }

    @Test("issue: a card to oneself and one that has already expired are refused; nothing is sent")
    func issueValidation() async throws {
        let sender = FakeInteractiveSendPort()
        let coordinator = make(sender: sender)
        await #expect(throws: HaloError.invalidInput("CARD_SELF")) { try await coordinator.issue(draft(recipient: alice), issuer: alice, in: room) }
        await #expect(throws: HaloError.invalidInput("CARD_EXPIRED")) {
            try await coordinator.issue(draft(expiresAt: Date(timeIntervalSince1970: 999)), issuer: alice, in: room)
        }
        await #expect(throws: HaloError.invalidInput("CARD")) { try await coordinator.issue(draft(title: "   "), issuer: alice, in: room) }
        #expect(sender.allSent.isEmpty)
        try await coordinator.issue(draft(expiresAt: Date(timeIntervalSince1970: 1_001)), issuer: alice, in: room)
        #expect(sender.sent(in: room).count == 1)
    }

    // MARK: Steps

    @Test("perform: a step the state doesn't allow throws and sends nothing")
    func notAllowed() async throws {
        let sender = FakeInteractiveSendPort()
        let coordinator = make(sender: sender)
        let (state, _) = try issued()
        await #expect(throws: HaloError.invalidInput("CARD_NOT_ALLOWED")) { try await coordinator.perform(.redeem, on: state, in: room, as: bob) }
        await #expect(throws: HaloError.invalidInput("CARD_NOT_ALLOWED")) { try await coordinator.perform(.accept, on: state, in: room, as: alice) }
        #expect(sender.allSent.isEmpty)
        let expired = try rootEvent(id: "$old", at: 100_000, expiresAt: 900_000)
        let late = try #require(CardModule.state(of: expired, in: [expired]))
        await #expect(throws: HaloError.invalidInput("CARD_NOT_ALLOWED")) { try await coordinator.perform(.accept, on: late, in: room, as: bob) }
    }

    @Test("perform: a notify-update to the other party is queued; a second step waits while the first isn't seen in the room")
    func pendingBlocks() async throws {
        let sender = FakeInteractiveSendPort()
        let coordinator = make(sender: sender)
        let (state, root) = try issued()
        try await coordinator.perform(.accept, on: state, in: room, as: bob)
        let sent = try #require(sender.sent(in: room).first)
        #expect(sent.role == .notifyUpdate && sent.mentions == [alice] && sent.relatesTo == root.eventID)
        #expect(await coordinator.pendingStep(for: root.eventID)?.op == .accept)
        await #expect(throws: HaloError.invalidInput("CARD_STEP_PENDING")) { try await coordinator.perform(.reject, on: state, in: room, as: bob) }
        #expect(sender.sent(in: room).count == 1)
    }

    @Test("perform: a failure is recorded; a new attempt replaces it")
    func failureThenRetry() async throws {
        let sender = FakeInteractiveSendPort()
        let coordinator = make(sender: sender)
        let (state, root) = try issued()
        sender.failNextSend(with: .network(retryable: true))
        await #expect(throws: HaloError.network(retryable: true)) { try await coordinator.perform(.accept, on: state, in: room, as: bob) }
        let failed = try #require(await coordinator.pendingStep(for: root.eventID))
        #expect(failed.failure == .network(retryable: true) && failed.opID == "op-000001")
        try await coordinator.perform(.accept, on: state, in: room, as: bob)
        let retried = try #require(await coordinator.pendingStep(for: root.eventID))
        #expect(retried.failure == nil && retried.opID == "op-000002")
        #expect(sender.sent(in: room).count == 1)
        await coordinator.discardFailure(for: root.eventID)
        #expect(await coordinator.pendingStep(for: root.eventID) != nil, "only failed steps are discarded")
    }

    @Test("discardFailure forgets a failed step; reconcile forgets one whose op_id is now in the room")
    func discardAndReconcile() async throws {
        let sender = FakeInteractiveSendPort()
        let coordinator = make(sender: sender)
        let (state, root) = try issued()
        sender.failNextSend()
        await #expect(throws: HaloError.self) { try await coordinator.perform(.accept, on: state, in: room, as: bob) }
        await coordinator.discardFailure(for: root.eventID)
        #expect(await coordinator.pendingStep(for: root.eventID) == nil)
        try await coordinator.perform(.accept, on: state, in: room, as: bob)
        await coordinator.reconcile(with: [root])
        #expect(await coordinator.pendingStep(for: root.eventID) != nil, "an unrelated event doesn't clear it")
        await coordinator.reconcile(with: [try step(.accept, on: root, by: bob, at: 600_000, opID: "op-000002")])
        #expect(await coordinator.pendingStep(for: root.eventID) == nil)
    }

    // MARK: Collection

    @Test("page: newest root first, a cursor to the next page, nil at the end; cards of other people stay out")
    func pagination() async throws {
        let index = FakeCardIndex()
        let carol = try UserID("@carol:x.org"), dave = try UserID("@dave:x.org")
        for number in 1...5 { index.add(try rootEvent(id: "$c\(number)", at: Int64(number) * 1_000), in: room) }
        let first = try rootEvent(id: "$c1", at: 1_000)
        index.add(try rootEvent(id: "$other", at: 9_000, issuer: carol, recipient: dave), in: room)
        index.add(try rootEvent(id: "$received", at: 500, issuer: carol, recipient: alice), in: room)
        index.add(try step(.accept, on: first, by: bob, at: 1_500, opID: "s1"), in: room)
        let coordinator = make(index: index)

        let one = try await coordinator.page(for: alice, after: nil, limit: 2)
        #expect(one.cards.map(\.id.rawValue) == ["$c5", "$c4"])
        let two = try await coordinator.page(for: alice, after: one.next, limit: 2)
        #expect(two.cards.map(\.id.rawValue) == ["$c3", "$c2"])
        let three = try await coordinator.page(for: alice, after: two.next, limit: 2)
        #expect(three.cards.map(\.id.rawValue) == ["$c1", "$received"] && three.next != nil)
        let four = try await coordinator.page(for: alice, after: three.next, limit: 2)
        #expect(four.cards.isEmpty && four.next == nil)
        let short = try await coordinator.page(for: alice, after: nil, limit: 50)
        #expect(short.cards.count == 6 && short.next == nil)

        let all = try await coordinator.collection(for: alice)
        #expect(all.map(\.id.rawValue) == ["$c5", "$c4", "$c3", "$c2", "$c1", "$received"])
        #expect(all.first { $0.id.rawValue == "$c1" }?.state.phase == .accepted, "steps come with their card")
        #expect(try await coordinator.collection(for: dave).map(\.id.rawValue) == ["$other"], "the recipient sees it too")
        let found = try await coordinator.card(room: room, root: EventID("$c3"))
        #expect(found?.room == room && found?.state.phase == .issued)
        #expect(try await coordinator.card(room: room, root: EventID("$none")) == nil)
    }

    @Test("a collection load clears the pending step whose event it contains; an unavailable index throws")
    func reconcilesOnLoad() async throws {
        let index = FakeCardIndex(), sender = FakeInteractiveSendPort()
        let coordinator = make(sender: sender, index: index)
        let (state, root) = try issued()
        index.add(root, in: room)
        try await coordinator.perform(.accept, on: state, in: room, as: bob)
        #expect(await coordinator.pendingStep(for: root.eventID) != nil)
        index.add(try step(.accept, on: root, by: bob, at: 600_000, opID: "op-000001"), in: room)
        _ = try await coordinator.collection(for: bob)
        #expect(await coordinator.pendingStep(for: root.eventID) == nil)
        index.fail(with: .storage(.unavailable))
        await #expect(throws: HaloError.storage(.unavailable)) { _ = try await coordinator.collection(for: bob) }
    }

    // MARK: Reminders

    @Test("expiryReminders: received, accepted, expiring cards get one reminder a day before, or at once when that has passed")
    func reminders() async throws {
        let day: Int64 = 86_400_000
        func collected(_ id: String, expiresAt: Int64?, accepted: Bool, recipient: UserID? = nil) throws -> CollectedCard {
            let root = try rootEvent(id: id, at: 100, recipient: recipient, expiresAt: expiresAt)
            let steps = accepted ? [try step(.accept, on: root, by: recipient ?? bob, at: 200, opID: "a\(id)")] : []
            return CollectedCard(room: room, state: try #require(CardModule.state(of: root, in: [root] + steps)))
        }
        let now = nowMilliseconds
        let cards = [
            try collected("$far", expiresAt: now + 3 * day, accepted: true),
            try collected("$soon", expiresAt: now + day / 2, accepted: true),
            try collected("$never", expiresAt: nil, accepted: true),
            try collected("$issued", expiresAt: now + 3 * day, accepted: false),
            try collected("$expired", expiresAt: now - 1, accepted: true),
            try collected("$given", expiresAt: now + 3 * day, accepted: true, recipient: try UserID("@carol:x.org")),
        ]
        let reminders = CardCoordinator.expiryReminders(cards, me: bob, at: now)
        #expect(reminders.map(\.identifier) == ["card-expiry:$far", "card-expiry:$soon"])
        #expect(reminders[0].fireAt == Date(timeIntervalSince1970: Double(now + 2 * day) / 1000))
        #expect(reminders[0].expiresAt == Date(timeIntervalSince1970: Double(now + 3 * day) / 1000) && reminders[0].title == "Breakfast in bed")
        #expect(reminders[1].fireAt == Date(timeIntervalSince1970: Double(now) / 1000), "less than a day left: at once")
        #expect(reminders[0].room == room)
    }
}
