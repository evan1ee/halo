import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// The signed-in person's open to-dos with a due date, read from the search index each time it changes, and their reminders.
/// It keeps nothing of its own: a to-do ticked on another device leaves with the next read.
@MainActor @Observable
public final class DueTodoCoordinator {
    public enum Content: Sendable, Equatable {
        case loading, loaded
        /// The index can't be read now (the phone is locked).
        case locked
        case failed(HaloError)
    }

    public private(set) var content = Content.loading
    /// Soonest first; the last ones read stay while a later read fails.
    public private(set) var todos: [DueTodo] = []

    /// The most lists read; the same as the To-dos page.
    static let maximum = 500

    @ObservationIgnored private var source: Source?
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    private let timeZone: @Sendable () -> TimeZone
    private let pause: @Sendable () async -> Void

    private struct Source {
        let index: any ListIndexPort
        let me: UserID
        let reminders: any LocalReminderPort
        let wantsReminders: @MainActor () -> Bool
    }

    /// `pause` runs between two reads: a sync writes the index many times in a row, and each read goes through every list.
    public init(timeZone: @escaping @Sendable () -> TimeZone = { .current }, pause: @escaping @Sendable () async -> Void = {
        try? await Task.sleep(for: .seconds(1))  // best-effort: cancelled when the account goes away
    }) {
        self.timeZone = timeZone
        self.pause = pause
    }

    /// - Parameter wantsReminders: the Settings switch, asked at each read.
    public func start(index: any ListIndexPort, me: UserID, changes: AsyncStream<Void>, reminders: any LocalReminderPort,
                      wantsReminders: @escaping @MainActor () -> Bool) {
        stop()
        source = Source(index: index, me: me, reminders: reminders, wantsReminders: wantsReminders)
        following = Task { [weak self, pause] in
            await self?.reload()
            for await _ in changes {
                await pause()
                guard !Task.isCancelled else { return }
                await self?.reload()
            }
        }
    }

    public func stop() {
        generation += 1
        following?.cancel()
        following = nil
        source = nil
        todos = []
        content = .loading
    }

    /// Reads again and schedules: also when the Settings switch or what a notification may say changed.
    public func reload() async {
        guard let source else { return }
        let started = generation
        let found: [DueTodo]
        do {
            found = ListCollection.dueTodos(ListCollection.entries(try await source.index.listsAndLedgers(limit: Self.maximum)), me: source.me)
        } catch {
            guard started == generation else { return }
            // What is scheduled stays: a locked phone still reminds.
            content = if case .storage(.unavailable) = error { .locked } else { .failed(error) }
            return
        }
        guard started == generation else { return }
        if found != todos { todos = found }
        if content != .loaded { content = .loaded }
        let zone = timeZone()
        await source.reminders.replace(.todo, with: source.wantsReminders() ? found.compactMap { $0.reminder(timeZone: zone) } : [])
    }
}
