import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

@MainActor @Suite("DueTodoCoordinator")
struct DueTodoCoordinatorTests {
    private let room = try! RoomID("!r:x.org")  // swiftlint:disable:this force_try
    private let me = try! UserID("@me:x.org")  // swiftlint:disable:this force_try
    private let index = FakeCardIndex()
    private let reminders = FakeLocalReminders()
    private let sender = FakeInteractiveSendPort()
    private let coordinator = DueTodoCoordinator(timeZone: { .gmt }, pause: {}, echo: {})

    private func addList(due: String?) throws {
        let message = try ListModule.outgoingRoot(.init(title: "Home", mode: .todo, items: [.init(id: "rent", text: "Rent", due: due)]))
        let content: [String: Any] = [InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: message.payload), "msgtype": "m.text", "body": message.body]
        let envelope = try #require(InteractiveCodec.decode(type: "m.room.message", content: content))
        index.add(InteractiveEvent(eventID: try EventID("$home"), sender: me, timestamp: 1, envelope: envelope), in: room)
    }

    /// Lets the following task run until `done`.
    private func settle(until done: () -> Bool) async {
        for _ in 0..<1_000 where !done() { await Task.yield() }
        #expect(done())
    }

    @Test("follows the index and schedules each to-do; the switch takes the reminders back but keeps the to-dos")
    func follows() async throws {
        try addList(due: "2027-01-02")
        let wants = Mutex(true)
        let (changes, change) = AsyncStream.makeStream(of: Void.self)
        coordinator.start(index: index, sender: sender, repairer: nil, me: me, changes: changes, reminders: reminders, wantsReminders: { wants.withLock { $0 } })
        await settle { reminders.latest(.todo)?.count == 1 }
        #expect(coordinator.content == .loaded && coordinator.todos.map(\.item.text) == ["Rent"])

        wants.withLock { $0 = false }
        await coordinator.reload()
        #expect(reminders.latest(.todo) == [] && coordinator.todos.count == 1)

        wants.withLock { $0 = true }
        index.remove(try EventID("$home"), in: room)
        change.yield()
        await settle { coordinator.todos.isEmpty }
        coordinator.stop()
    }

    @Test("a locked phone or a failed read leaves what is scheduled alone")
    func failures() async throws {
        try addList(due: "2027-01-02")
        coordinator.start(index: index, sender: sender, repairer: nil, me: me, changes: AsyncStream { $0.finish() }, reminders: reminders, wantsReminders: { true })
        await settle { reminders.count(.todo) == 1 }
        index.fail(with: .storage(.unavailable))
        await coordinator.reload()
        #expect(coordinator.content == .locked && coordinator.todos.count == 1 && reminders.count(.todo) == 1)
        index.fail(with: .storage(.corrupted))
        await coordinator.reload()
        #expect(coordinator.content == .failed(.storage(.corrupted)) && reminders.count(.todo) == 1)
        coordinator.stop()
        #expect(coordinator.todos.isEmpty)
    }

    @Test("a tick goes to the list's chat and shows as being saved until the server's copy is read; one that can't be sent says so")
    func tick() async throws {
        try addList(due: "2027-01-02")
        let repairer = FakeCardIndexRepair()
        coordinator.start(index: index, sender: sender, repairer: repairer, me: me, changes: AsyncStream { $0.finish() }, reminders: reminders, wantsReminders: { true })
        await settle { coordinator.todos.count == 1 }
        let todo = try #require(coordinator.todos.first)

        sender.failNextSend()
        await coordinator.tick(todo)
        #expect(coordinator.failures[todo.id] == .network(retryable: true) && coordinator.ticking.isEmpty)

        await coordinator.tick(todo)
        #expect(coordinator.failures.isEmpty && coordinator.ticking == [todo.id] && coordinator.todos == [todo], "not done until it is in the chat")
        let sent = try #require(sender.sent(in: room).first)
        #expect(sent.role == .update && sent.relatesTo == todo.list)
        #expect(repairer.requests.last?.map(\.root) == [todo.list])

        let content: [String: Any] = [InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: sent.payload),
                                      "m.relates_to": ["rel_type": "m.reference", "event_id": "$home"]]
        let envelope = try #require(InteractiveCodec.decode(type: InteractiveCodec.updateEventType, content: content))
        index.add(InteractiveEvent(eventID: try EventID("$tick"), sender: me, timestamp: 2, envelope: envelope), in: room)
        repairer.answer([room])
        await coordinator.refresh()
        #expect(coordinator.todos.isEmpty && coordinator.ticking.isEmpty && reminders.latest(.todo) == [])
        coordinator.stop()
    }
}
