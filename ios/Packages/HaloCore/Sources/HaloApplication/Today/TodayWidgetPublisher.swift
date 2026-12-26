import Foundation
import HaloDomain
import HaloFoundation

/// Gives the Today widget its copy of what is due for the active account. It compares with what is stored rather than with what
/// it remembers, because signing out deletes the files behind it.
public actor TodayWidgetPublisher {
    /// What is due, once both parts were read. A list that is still loading or can't be read must not look like an empty one.
    public struct Due: Sendable, Equatable {
        public let todos: [DueTodo]
        public let reminders: [MessageReminder]

        public init(todos: [DueTodo], reminders: [MessageReminder]) {
            self.todos = todos
            self.reminders = reminders
        }
    }

    /// Unchanged content is stored again after this long, so the widget doesn't call it old.
    static let refreshInterval: TimeInterval = 3_600

    private let port: any TodayWidgetPort
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone
    private let makeRevision: @Sendable () -> String

    public init(
        port: any TodayWidgetPort, now: @escaping @Sendable () -> Date = { Date() }, timeZone: @escaping @Sendable () -> TimeZone = { .current },
        makeRevision: @escaping @Sendable () -> String = { UUID().uuidString }
    ) {
        self.port = port
        self.now = now
        self.timeZone = timeZone
        self.makeRevision = makeRevision
    }

    /// - Parameters:
    ///   - account: the active account's `AccountHash`. Another account's copy goes at once, before this one's is known.
    ///   - due: `nil` while it isn't known: the last copy stays, without its titles if they aren't allowed any more.
    public func update(account: String, wantsTitles: Bool, appLockEnabled: Bool, due: Due?) {
        var stored = port.record()
        var changed = false
        if let other = stored, other.account != account {
            port.clear()
            stored = nil
            changed = true
        }
        let allowsTitles = wantsTitles && !appLockEnabled
        if !allowsTitles { port.removeTitles() }

        var next: TodayWidgetRecord?
        if let due {
            next = record(of: due, account: account, wantsTitles: wantsTitles)
            if allowsTitles { next?.titlesRevision = publishTitles(of: due, stored: stored?.titlesRevision) }
        } else {
            next = stored
            next?.wantsTitles = wantsTitles
            if !allowsTitles { next?.titlesRevision = nil }
        }
        if let next, needsSaving(next, over: stored) {
            port.save(next)
            changed = true
        }
        if changed { port.reload() }
    }

    private func needsSaving(_ next: TodayWidgetRecord, over stored: TodayWidgetRecord?) -> Bool {
        guard let stored else { return true }
        var same = next
        same.updatedAt = stored.updatedAt
        return same != stored || abs(next.updatedAt.timeIntervalSince(stored.updatedAt)) >= Self.refreshInterval
    }

    private func record(of due: Due, account: String, wantsTitles: Bool) -> TodayWidgetRecord {
        let zone = timeZone(), last = lastDay
        return TodayWidgetRecord(
            account: account, todoDays: due.todos.map(\.day).filter { $0 <= last }.sorted().map(\.wire),
            reminders: due.reminders.map(\.fireAt).filter { DueDay($0, timeZone: zone) <= last }.sorted(),
            wantsTitles: wantsTitles, titlesRevision: nil, updatedAt: now())
    }

    private var lastDay: DueDay { DueDay(now(), timeZone: timeZone()).adding(days: TodayWidgetRecord.window) }

    /// The revision under which the titles are stored; `nil` when they couldn't be.
    private func publishTitles(of due: Due, stored revision: String?) -> String? {
        let last = lastDay
        let items = due.todos.filter { $0.day <= last }.sorted { ($0.day, $0.id) < ($1.day, $1.id) }.prefix(TodayWidgetTitles.limit).map {
            TodayWidgetTitles.Item(day: $0.day.wire, text: String($0.item.text.prefix(TodayWidgetTitles.maximumLength)))
        }
        if let old = port.titles(), old.revision == revision, old.items == items { return revision }
        let titles = TodayWidgetTitles(revision: makeRevision(), items: items)
        guard port.save(titles) else {
            port.removeTitles()
            return nil
        }
        return titles.revision
    }
}
