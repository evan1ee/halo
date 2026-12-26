import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

@Suite("InteractiveMessageCoordinator (M23-3)")
struct InteractiveMessageCoordinatorTests {
    let room = try! RoomID("!r:x.org")  // swiftlint:disable:this force_try
    let rootID = try! EventID("$root")  // swiftlint:disable:this force_try
    let me = try! UserID("@me:x.org")  // swiftlint:disable:this force_try
    let bob = try! UserID("@bob:x.org")  // swiftlint:disable:this force_try

    func make(_ port: FakeTimelinePort) async throws -> InteractiveMessageCoordinator {
        port.addRoom(room)
        let counter = Mutex(0)
        let session = try await port.open(room: room)
        return InteractiveMessageCoordinator(
            session: { session }, random: SeededRandomNumberGenerator(seed: 3),
            makeOpID: { "op\(counter.withLock { $0 += 1; return $0 })" })
    }

    @Test("roots: dice, effect and list go out as roots with their fallback text")
    func roots() async throws {
        let port = FakeTimelinePort()
        let coordinator = try await make(port)
        let roll = try await coordinator.rollDice(count: 2, sides: 6)
        try await coordinator.sendEffect(.celebrationBurst, text: nil)
        try await coordinator.createList(title: " Groceries ", mode: .checklist, items: [.init(text: "Milk"), .init(text: "  "), .init(text: "Eggs")])
        let sent = port.sentInteractive(in: room)
        #expect(sent.map(\.role) == [.root, .root, .root])
        #expect(sent[0].body == DiceModule.fallback(roll))
        #expect(sent[1].body == "🎉 started the party")
        #expect(sent[2].body == "☑️ Checklist: Groceries\n• Milk\n• Eggs", "blank items are dropped, the title trimmed")
    }

    @Test("an operation is pending until its update is in the timeline; a failed one keeps its error until discarded")
    func pending() async throws {
        let port = FakeTimelinePort()
        let coordinator = try await make(port)
        try await coordinator.check(item: "k3f9q2", checked: true, in: rootID)
        var pending = await coordinator.pendingOperations(for: rootID)
        #expect(pending.map(\.opID) == ["op1"] && pending[0].checked == true && pending[0].failure == nil)
        let sent = try #require(port.sentInteractive(in: room).first)
        #expect(sent.role == .update && sent.relatesTo == rootID)

        let envelope = InteractiveEnvelope(role: .update, kind: .list, version: 1, op: "item.check", opID: "op1", data: Data("{}".utf8), relatesTo: rootID)
        await coordinator.reconcile(with: [InteractiveEvent(eventID: try EventID("$u"), sender: me, timestamp: 1, envelope: envelope)])
        #expect(await coordinator.pendingOperations(for: rootID).isEmpty)

        port.failNextInteractive(in: room, with: .network(retryable: true))
        await #expect(throws: HaloError.network(retryable: true)) { try await coordinator.removeItem("k3f9q2", from: rootID) }
        pending = await coordinator.pendingOperations(for: rootID)
        #expect(pending.count == 1 && pending[0].failure == .network(retryable: true))
        await coordinator.discard(opID: pending[0].opID)
        #expect(await coordinator.pendingOperations(for: rootID).isEmpty)
    }

    @Test("due dates travel with new items, and as a silent change that stays pending with the day it sets")
    func due() async throws {
        let port = FakeTimelinePort()
        let coordinator = try await make(port)
        let day = try #require(DueDay(wire: "2027-01-02"))
        try await coordinator.createList(title: "Home", mode: .todo, items: [.init(text: "Rent", due: day)])
        try await coordinator.addItem("Keys", due: day, to: rootID)
        try await coordinator.setDue(day, item: "k3f9q2", in: rootID)
        try await coordinator.setDue(nil, item: "k3f9q2", in: rootID)
        let sent = port.sentInteractive(in: room)
        let payloads = sent.map { String(decoding: $0.payload, as: UTF8.self) }
        #expect(payloads.map { $0.contains("\"due\":\"2027-01-02\"") } == [true, true, true, false])
        #expect(sent[2].role == .update && payloads[2].contains("item.due"))
        let pending = await coordinator.pendingOperations(for: rootID).filter { $0.listOp == .due }
        #expect(pending.map(\.due) == [.set(day), .clear])
    }

    @Test("Lucky Wheel (D197): a root with trimmed items, then spins as silent updates; a second tap waits for the first")
    func wheel() async throws {
        let port = FakeTimelinePort()
        let coordinator = try await make(port)
        try await coordinator.createWheel(title: " Prizes ", description: "  ",
                                          items: [("100 Coins", 1, false), ("  ", 5, false), ("Nothing", 3, true)], maxPlays: 2)
        let root = try #require(port.sentInteractive(in: room).first)
        #expect(root.role == .root && root.body.hasPrefix("🎡 Lucky Wheel: Prizes (2 spins each)"))
        let object = try #require(try JSONSerialization.jsonObject(with: root.payload) as? [String: Any])
        let envelope = try #require(InteractiveCodec.decode(type: "m.room.message",
            content: ["msgtype": "m.text", "body": root.body, InteractiveCodec.contentKey: object]))
        let wheel = try #require(WheelModule.decodeRoot(envelope))
        #expect(wheel.items.map(\.label) == ["100 Coins", "Nothing"] && wheel.items.map(\.weight) == [1, 3])
        #expect(wheel.items[1].isLose && wheel.description == nil && wheel.maxPlays == 2)

        let opID = try await coordinator.spin(wheel: rootID)
        let spin = try #require(port.sentInteractive(in: room).last)
        #expect(spin.role == .update && spin.relatesTo == rootID && opID == "op1")
        // Until the first spin is in the timeline, another tap is refused (no double spend from a double tap).
        await #expect(throws: HaloError.invalidInput("WHEEL_SPINNING")) { try await coordinator.spin(wheel: rootID) }
        let echo = InteractiveEnvelope(role: .update, kind: .wheel, version: 1, op: "wheel.spin", opID: opID, data: Data("{}".utf8), relatesTo: rootID)
        await coordinator.reconcile(with: [InteractiveEvent(eventID: try EventID("$s1"), sender: me, timestamp: 1, envelope: echo)])
        #expect(try await coordinator.spin(wheel: rootID) == "op2")

        // A spin that failed to send doesn't block the next one.
        await coordinator.reconcile(with: [InteractiveEvent(eventID: try EventID("$s2"), sender: me, timestamp: 2,
            envelope: InteractiveEnvelope(role: .update, kind: .wheel, version: 1, op: "wheel.spin", opID: "op2", data: Data("{}".utf8), relatesTo: rootID))])
        port.failNextInteractive(in: room, with: .network(retryable: true))
        await #expect(throws: HaloError.network(retryable: true)) { try await coordinator.spin(wheel: rootID) }
        #expect(try await coordinator.spin(wheel: rootID) == "op4")
    }

    @Test("assigning someone else notifies them; taking an item yourself is silent")
    func assignment() async throws {
        let port = FakeTimelinePort()
        let coordinator = try await make(port)
        let root = ListModule.Root(title: "Venue", mode: .todo, items: [.init(id: "aaaaaa", text: "Book the venue")])
        let item = ListModule.reduce(root, creator: me, operations: []).items[0]
        try await coordinator.assign(item, to: bob, assigneeName: "Bob", me: me, in: rootID)
        try await coordinator.assign(item, to: me, assigneeName: "me", me: me, in: rootID)
        let sent = port.sentInteractive(in: room)
        #expect(sent.map(\.role) == [.notifyUpdate, .update])
        #expect(sent[0].mentions == [bob] && sent[0].body == "📌 assigned “Book the venue” to Bob")
        #expect(sent[1].mentions.isEmpty)
    }

    @Test("ledgers (M23-8): a root, then expenses, settlements and voids as pending updates; invalid ones never leave")
    func ledgers() async throws {
        let port = FakeTimelinePort()
        let coordinator = try await make(port)
        try await coordinator.createLedger(title: " Lisbon ", currency: "eur")
        #expect(port.sentInteractive(in: room).last?.body == "💰 Shared expenses: Lisbon (EUR)")

        try await coordinator.addExpense(payer: me, amountMinor: 4200, description: "Dinner", split: .equal(between: [me.rawValue, bob.rawValue]), to: rootID)
        try await coordinator.settle(from: bob, to: me, amountMinor: 2100, in: rootID)
        let pending = await coordinator.pendingOperations(for: rootID)
        #expect(pending.map(\.op) == ["expense.add", "settle.add"])
        #expect(port.sentInteractive(in: room).suffix(2).allSatisfy { $0.role == .update && $0.relatesTo == rootID })

        let entry = LedgerModule.Entry(value: .expense(.init(id: "abc123", payer: me.rawValue, amountMinor: 1, description: "x",
                                                             split: .equal(between: [me.rawValue]))), addedBy: me, timestamp: 1)
        try await coordinator.void(entry, in: rootID)
        #expect(await coordinator.pendingOperations(for: rootID).last?.op == "expense.void")

        let before = port.sentInteractive(in: room).count
        await #expect(throws: HaloError.invalidInput("LEDGER_EXPENSE")) {
            try await coordinator.addExpense(payer: me, amountMinor: 100, description: "x", split: .amounts([me.rawValue: 99]), to: rootID)
        }
        await #expect(throws: HaloError.invalidInput("LEDGER_SETTLEMENT")) { try await coordinator.settle(from: me, to: me, amountMinor: 5, in: rootID) }
        await #expect(throws: HaloError.invalidInput("LEDGER")) { try await coordinator.createLedger(title: "Trip", currency: "EURO") }
        #expect(port.sentInteractive(in: room).count == before, "nothing invalid is sent")
    }
}
