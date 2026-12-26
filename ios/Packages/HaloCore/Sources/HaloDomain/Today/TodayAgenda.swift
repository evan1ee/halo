import Foundation
import HaloFoundation

/// The to-dos and message reminders of the Today page, by day. Derived each time it is shown; nothing of it is kept.
public struct TodayAgenda: Sendable, Equatable {
    public enum Entry: Sendable, Equatable, Identifiable {
        case todo(DueTodo)
        case reminder(MessageReminder)

        public var id: String {
            switch self {
            case .todo(let todo): "todo:" + todo.id
            case .reminder(let reminder): "reminder:" + reminder.id
            }
        }
    }

    public private(set) var overdue: [Entry] = []
    /// Also a reminder whose time today has passed: it stays until it is finished.
    public private(set) var today: [Entry] = []
    public private(set) var week: [Entry] = []
    /// Reminders after that: this page is the only list of them. Later to-dos are on the To-dos page.
    public private(set) var later: [Entry] = []

    public static let days = 7

    /// What the chat list says is waiting today.
    public var dueCount: Int { overdue.count + today.count }
    public var isEmpty: Bool { overdue.isEmpty && today.isEmpty && week.isEmpty && later.isEmpty }

    public init(todos: [DueTodo], reminders: [MessageReminder], now: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        let today = DueDay(now, timeZone: timeZone), last = today.adding(days: Self.days)
        // A to-do has no time: it comes before the reminders of its day.
        let entries: [(day: DueDay, time: Date, entry: Entry)] = todos.map { ($0.day, .distantPast, .todo($0)) }
            + reminders.map { (DueDay($0.fireAt, timeZone: timeZone), $0.fireAt, .reminder($0)) }
        for (day, _, entry) in entries.sorted(by: { ($0.day, $0.time, $0.entry.id) < ($1.day, $1.time, $1.entry.id) }) {
            if day < today {
                overdue.append(entry)
            } else if day == today {
                self.today.append(entry)
            } else if day <= last {
                week.append(entry)
            } else if case .reminder = entry {
                later.append(entry)
            }
        }
    }
}
