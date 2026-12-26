import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureToday

@MainActor @Suite("Today page")
struct TodayViewModelTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let index = FakeCardIndex(), store = FakeMessageReminders()
    private let todos = DueTodoCoordinator(timeZone: { .gmt }, pause: {}, echo: {})
    private let reminders = ReminderCoordinator()

    private func model(cards: Int = 0, mentions: [TodayMention] = []) -> TodayViewModel {
        TodayViewModel(todos: todos, reminders: reminders, environment: TodayEnvironment(chatName: { _ in "Home" }, waitingCards: { cards }, mentions: { mentions }))
    }

    private func startTodos() throws {
        todos.start(index: index, sender: FakeInteractiveSendPort(), repairer: nil, me: try UserID("@me:x.org"), changes: AsyncStream { $0.finish() },
                    reminders: FakeLocalReminders(), wantsReminders: { true })
    }

    @Test("says nothing is there only once the to-dos are known, and not while a card or a mention waits")
    func empty() async throws {
        let model = model()
        #expect(!model.isEmpty(at: now), "still loading")
        try startTodos()
        index.fail(with: .storage(.unavailable))
        await model.refresh()
        #expect(model.todoContent == .locked && !model.isEmpty(at: now))
        index.fail(with: nil)
        await model.refresh()
        #expect(model.isEmpty(at: now))
        #expect(!self.model(cards: 1).isEmpty(at: now))
        #expect(!self.model(mentions: [.init(room: try RoomID("!r:x.org"), name: "Home", count: 2)]).isEmpty(at: now))
        todos.stop()
    }

    @Test("a reminder is finished or moved; one that can't be says so and stays")
    func reminder() async throws {
        let model = model(), room = try RoomID("!r:x.org")
        await reminders.attach(store: store, scheduler: FakeLocalReminders())
        let reminder = MessageReminder(room: room, event: try EventID("$e"), senderName: "Ann", preview: "Call", fireAt: now, createdAt: now)
        try await reminders.set(reminder)
        #expect(model.agenda(at: now).dueCount == 1)

        await model.move(reminder, to: now.addingTimeInterval(30 * 86_400))
        #expect(model.agenda(at: now).later.count == 1 && model.error == nil)

        store.fail(with: .storage(.unavailable))
        await model.finish(reminder)
        #expect(model.error != nil && !model.agenda(at: now).isEmpty)
        store.fail(with: nil)
        await model.finish(reminder)
        #expect(model.error == nil && model.agenda(at: now).isEmpty)
    }
}
