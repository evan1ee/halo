import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// A chat with unread messages that mention the person, as the chat list counts them.
public struct TodayMention: Sendable, Equatable, Identifiable {
    public let room: RoomID
    public let name: String
    public let count: Int
    public var id: RoomID { room }

    public init(room: RoomID, name: String, count: Int) {
        self.room = room
        self.name = name
        self.count = count
    }
}

/// What the Today page shows from other features. Read while it is drawn, so it follows them.
public struct TodayEnvironment {
    public var chatName: @MainActor (RoomID) -> String?
    public var waitingCards: @MainActor () -> Int
    public var mentions: @MainActor () -> [TodayMention]

    public init(chatName: @escaping @MainActor (RoomID) -> String?, waitingCards: @escaping @MainActor () -> Int,
                mentions: @escaping @MainActor () -> [TodayMention]) {
        self.chatName = chatName
        self.waitingCards = waitingCards
        self.mentions = mentions
    }
}

/// The Today page: what is due, from every chat. It keeps nothing: every section is another feature's own state.
@MainActor @Observable
public final class TodayViewModel {
    private let todos: DueTodoCoordinator
    private let reminders: ReminderCoordinator
    private let environment: TodayEnvironment
    /// Why the last change of a reminder didn't work.
    public private(set) var error: String?

    public init(todos: DueTodoCoordinator, reminders: ReminderCoordinator, environment: TodayEnvironment) {
        self.todos = todos
        self.reminders = reminders
        self.environment = environment
    }

    public func agenda(at now: Date) -> TodayAgenda { TodayAgenda(todos: todos.todos, reminders: reminders.reminders, now: now) }
    /// The to-dos load on their own; the other sections don't wait for them.
    public var todoContent: DueTodoCoordinator.Content { todos.content }
    public var waitingCards: Int { environment.waitingCards() }
    public var mentions: [TodayMention] { environment.mentions() }
    public func chatName(_ room: RoomID) -> String? { environment.chatName(room) }

    /// Nothing anywhere, and the to-dos are known: an empty page that is still loading or locked would lie.
    public func isEmpty(at now: Date) -> Bool {
        todoContent == .loaded && agenda(at: now).isEmpty && waitingCards == 0 && mentions.isEmpty
    }

    public func refresh() async { await todos.refresh() }

    public func isTicking(_ todo: DueTodo) -> Bool { todos.ticking.contains(todo.id) }
    public func failure(_ todo: DueTodo) -> String? { todos.failures[todo.id].map { HaloErrorCopy.message(for: $0, during: .sendInteractive) } }
    public func tick(_ todo: DueTodo) async { await todos.tick(todo) }

    public func finish(_ reminder: MessageReminder) async {
        error = nil
        do {
            try await reminders.remove(event: reminder.event, in: reminder.room)
        } catch {
            self.error = String(localized: "The reminder couldn't be finished. Try again.", bundle: .module)
        }
    }

    public func move(_ reminder: MessageReminder, to date: Date) async {
        error = nil
        do {
            try await reminders.move(reminder, to: date)
        } catch {
            self.error = String(localized: "The reminder couldn't be moved. Try again.", bundle: .module)
        }
    }

    public func dismissError() { error = nil }
}
