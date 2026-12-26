import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

@MainActor @Suite("ReminderCoordinator")
struct ReminderCoordinatorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func reminder(_ event: String = "$e", in delay: TimeInterval = 3_600) throws -> MessageReminder {
        MessageReminder(room: try RoomID("!r:x.org"), event: try EventID(event), senderName: "Ann", preview: "Call the plumber",
                        fireAt: now.addingTimeInterval(delay), createdAt: now)
    }

    @Test("set, move and remove are kept first and then scheduled")
    func lifecycle() async throws {
        let store = FakeMessageReminders(), scheduler = FakeLocalReminders(), coordinator = ReminderCoordinator()
        #expect(!coordinator.isAvailable)
        await #expect(throws: HaloError.storage(.unavailable)) { try await coordinator.set(try reminder()) }
        await coordinator.attach(store: store, scheduler: scheduler)
        #expect(coordinator.isAvailable)

        let first = try reminder()
        try await coordinator.set(first)
        #expect(coordinator.reminder(for: first.event, in: first.room) == first && scheduler.latest(.message) == [first.local])
        let later = now.addingTimeInterval(7_200)
        try await coordinator.move(first, to: later)
        #expect(coordinator.reminders.map(\.fireAt) == [later], "one reminder per message")
        #expect(coordinator.due(at: now).isEmpty && coordinator.due(at: later).count == 1)
        try await coordinator.remove(event: first.event, in: first.room)
        #expect(coordinator.reminders.isEmpty && scheduler.latest(.message) == [])
    }

    @Test("a reminder that couldn't be kept isn't shown or scheduled; an unreadable store leaves what is scheduled alone")
    func failures() async throws {
        let store = FakeMessageReminders(), scheduler = FakeLocalReminders(), coordinator = ReminderCoordinator()
        await coordinator.attach(store: store, scheduler: scheduler)
        store.fail(with: .storage(.unavailable))
        await #expect(throws: HaloError.storage(.unavailable)) { try await coordinator.set(try reminder()) }
        await coordinator.reload()
        #expect(coordinator.reminders.isEmpty && scheduler.count(.message) == 1, "only the call from attaching")
    }

    @Test("a deleted message loses its text and sender but keeps its reminder; each message is asked about once an hour")
    func deleted() async throws {
        let gone = try reminder("$gone"), kept = try reminder("$kept", in: 60)
        let clock = Mutex(now), asked = Mutex<[EventID]>([])
        let scheduler = FakeLocalReminders(), store = FakeMessageReminders([gone, kept])
        let coordinator = ReminderCoordinator(now: { clock.withLock { $0 } })
        await coordinator.attach(store: store, scheduler: scheduler) { event, _ in
            asked.withLock { $0.append(event) }
            return event == gone.event ? .gone : .unchanged
        }
        await coordinator.forgetDeletedMessages()
        #expect(try await store.all() == [kept, gone.withoutContent()])
        #expect(scheduler.latest(.message)?.last?.content == .message(sender: nil, preview: nil))
        await coordinator.forgetDeletedMessages()
        #expect(asked.withLock { $0 } == [kept.event, gone.event])
        clock.withLock { $0 += 3_600 }
        await coordinator.forgetDeletedMessages()
        #expect(asked.withLock { $0 } == [kept.event, gone.event, kept.event])
    }

    @Test("offline says nothing about a message, and it is asked again")
    func offline() async throws {
        let store = FakeMessageReminders([try reminder()]), asked = Mutex(0), coordinator = ReminderCoordinator()
        await coordinator.attach(store: store, scheduler: FakeLocalReminders()) { _, _ throws(HaloError) in
            asked.withLock { $0 += 1 }
            throw .network(retryable: true)
        }
        await coordinator.forgetDeletedMessages()
        await coordinator.forgetDeletedMessages()
        #expect(asked.withLock { $0 } == 2 && coordinator.reminders.first?.preview != nil)
    }

    @Test("signing out forgets the reminders in memory and leaves the next account's alone")
    func detach() async throws {
        let coordinator = ReminderCoordinator()
        await coordinator.attach(store: FakeMessageReminders([try reminder()]), scheduler: FakeLocalReminders())
        #expect(coordinator.reminders.count == 1)
        coordinator.detach()
        #expect(coordinator.reminders.isEmpty && !coordinator.isAvailable)
        await coordinator.attach(store: FakeMessageReminders(), scheduler: FakeLocalReminders())
        #expect(coordinator.reminders.isEmpty)
    }
}
