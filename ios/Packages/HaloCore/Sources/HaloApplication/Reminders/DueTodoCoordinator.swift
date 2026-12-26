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

    /// To-dos ticked here whose tick isn't in the index yet, by `DueTodo.id`: shown as being saved, not as done.
    public private(set) var ticking: Set<String> = []
    /// Why the last tick of a to-do couldn't be sent.
    public private(set) var failures: [String: HaloError] = [:]

    /// The most lists read, and the most compared with the server at once; the same as the To-dos page.
    static let maximum = 500
    static let resyncLimit = 25

    @ObservationIgnored private var source: Source?
    @ObservationIgnored private var following: Task<Void, Never>?
    @ObservationIgnored private var generation = 0
    /// What the index holds of each list with a due to-do, for a comparison with the server.
    @ObservationIgnored private var requests: [CardResyncRequest] = []
    private let timeZone: @Sendable () -> TimeZone
    private let pause: @Sendable () async -> Void
    private let echo: @Sendable () async -> Void

    private struct Source {
        let index: any ListIndexPort
        let sender: any InteractiveSendPort
        let repairer: (any CardIndexRepairPort)?
        let me: UserID
        let reminders: any LocalReminderPort
        let wantsReminders: @MainActor () -> Bool
    }

    /// `pause` runs between two reads: a sync writes the index many times in a row, and each read goes through every list.
    /// `echo` runs before the server is asked for a tick, in case the live lane doesn't follow that room.
    public init(
        timeZone: @escaping @Sendable () -> TimeZone = { .current },
        pause: @escaping @Sendable () async -> Void = {
            try? await Task.sleep(for: .seconds(1))  // best-effort: cancelled when the account goes away
        },
        echo: @escaping @Sendable () async -> Void = {
            try? await Task.sleep(for: .seconds(3))  // best-effort: cancelled with the app
        }
    ) {
        self.timeZone = timeZone
        self.pause = pause
        self.echo = echo
    }

    /// - Parameter wantsReminders: the Settings switch, asked at each read.
    public func start(index: any ListIndexPort, sender: any InteractiveSendPort, repairer: (any CardIndexRepairPort)?, me: UserID,
                      changes: AsyncStream<Void>, reminders: any LocalReminderPort, wantsReminders: @escaping @MainActor () -> Bool) {
        stop()
        source = Source(index: index, sender: sender, repairer: repairer, me: me, reminders: reminders, wantsReminders: wantsReminders)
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
        requests = []
        ticking = []
        failures = [:]
        todos = []
        content = .loading
    }

    /// Reads again and schedules: also when the Settings switch or what a notification may say changed.
    public func reload() async {
        guard let source else { return }
        let started = generation
        let entries: [ListCollection.Entry]
        do {
            entries = ListCollection.entries(try await source.index.listsAndLedgers(limit: Self.maximum))
        } catch {
            guard started == generation else { return }
            // What is scheduled stays: a locked phone still reminds.
            content = if case .storage(.unavailable) = error { .locked } else { .failed(error) }
            return
        }
        guard started == generation else { return }
        let found = ListCollection.dueTodos(entries, me: source.me)
        let lists = Set(found.map(\.list)), ids = Set(found.map(\.id))
        requests = entries.filter { lists.contains($0.id) }.map { CardResyncRequest(room: $0.room, root: $0.id, indexedSteps: $0.steps) }
        if found != todos { todos = found }
        if !ticking.isSubset(of: ids) { ticking.formIntersection(ids) }
        if failures.keys.contains(where: { !ids.contains($0) }) { failures = failures.filter { ids.contains($0.key) } }
        if content != .loaded { content = .loaded }
        let zone = timeZone()
        await source.reminders.replace(.todo, with: source.wantsReminders() ? found.compactMap { $0.reminder(timeZone: zone) } : [])
    }

    /// Reads again, then compares the lists with the server: another person may have ticked something this device didn't see.
    public func refresh() async {
        await reload()
        await resync(Array(requests.prefix(Self.resyncLimit)))
    }

    /// Ticks a to-do for everyone in its chat. It stays, as being saved, until the tick is in the index.
    public func tick(_ todo: DueTodo) async {
        guard let source, !ticking.contains(todo.id) else { return }
        let started = generation
        ticking.insert(todo.id)
        failures[todo.id] = nil
        let messages = InteractiveMessageCoordinator(send: { message throws(HaloError) in try await source.sender.send(message, to: todo.room) })
        do {
            try await messages.check(item: todo.item.id, checked: true, in: todo.list)
        } catch {
            guard started == generation else { return }
            ticking.remove(todo.id)
            failures[todo.id] = error
            return
        }
        await echo()
        guard started == generation, ticking.contains(todo.id) else { return }
        await resync(requests.filter { $0.root == todo.list })
    }

    private func resync(_ lists: [CardResyncRequest]) async {
        guard let repairer = source?.repairer, !lists.isEmpty else { return }
        guard let changed = try? await repairer.repair(lists), !changed.isEmpty else { return }  // best-effort: offline; the next refresh asks again
        await reload()
    }
}
