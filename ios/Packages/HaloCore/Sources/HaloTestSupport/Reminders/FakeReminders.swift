import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// `MessageReminderPort` in memory.
public final class FakeMessageReminders: MessageReminderPort, Sendable {
    private struct State {
        var rows: [String: MessageReminder] = [:]
        var failure: HaloError?
    }

    private let state = Mutex(State())

    public init(_ reminders: [MessageReminder] = []) {
        state.withLock { state in for reminder in reminders { state.rows[reminder.id] = reminder } }
    }

    /// Every call throws `error` until it is set to nil.
    public func fail(with error: HaloError?) { state.withLock { $0.failure = error } }

    public func all() async throws(HaloError) -> [MessageReminder] {
        try check()
        return state.withLock { $0.rows.values.sorted { ($0.fireAt, $0.id) < ($1.fireAt, $1.id) } }
    }

    public func save(_ reminder: MessageReminder) async throws(HaloError) {
        try check()
        state.withLock { $0.rows[reminder.id] = reminder }
    }

    public func remove(event: EventID, in room: RoomID) async throws(HaloError) {
        try check()
        state.withLock { state in state.rows = state.rows.filter { !($0.value.event == event && $0.value.room == room) } }
    }

    private func check() throws(HaloError) {
        if let failure = state.withLock({ $0.failure }) { throw failure }
    }
}

/// Records what `replace` was asked for.
public final class FakeLocalReminders: LocalReminderPort, Sendable {
    private let state = Mutex<[(kind: LocalReminder.Kind, reminders: [LocalReminder])]>([])

    public init() {}

    /// How often `kind` was replaced.
    public func count(_ kind: LocalReminder.Kind) -> Int { state.withLock { $0.count { $0.kind == kind } } }
    /// What the last call for `kind` asked for; nil when there was none.
    public func latest(_ kind: LocalReminder.Kind) -> [LocalReminder]? { state.withLock { $0.last { $0.kind == kind }?.reminders } }

    public func replace(_ kind: LocalReminder.Kind, with reminders: [LocalReminder]) async { state.withLock { $0.append((kind, reminders)) } }
}
