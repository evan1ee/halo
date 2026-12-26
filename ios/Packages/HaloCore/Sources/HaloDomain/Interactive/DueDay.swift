import Foundation
import HaloFoundation

/// A to-do's due date: a day of the Gregorian calendar without a time zone, so "Friday" is Friday for everyone in the chat.
public struct DueDay: Sendable, Hashable, Comparable {
    public let year: Int
    public let month: Int
    public let day: Int

    /// The protocol's `YYYY-MM-DD`. Its rule takes any day up to 31 on every client, so a list can hold 2027-02-31: there is no such
    /// day to show or remind on, and this is `nil`.
    public init?(wire: String) {
        guard ListModule.isValidDate(wire) else { return nil }
        let parts = wire.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, parts[0] > 0,
              DateComponents(year: parts[0], month: parts[1], day: parts[2]).isValidDate(in: Self.calendar(.gmt)) else { return nil }
        (year, month, day) = (parts[0], parts[1], parts[2])
    }

    /// The day `date` is in, in `timeZone`.
    public init(_ date: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        let parts = Self.calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        (year, month, day) = (parts.year ?? 1, parts.month ?? 1, parts.day ?? 1)
    }

    public var wire: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// `hour` o'clock on this day in `timeZone`; the next time that exists when the clocks skip it.
    public func time(_ hour: Int = 0, in timeZone: TimeZone = .autoupdatingCurrent) -> Date? {
        let calendar = Self.calendar(timeZone)
        guard let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) else { return nil }
        return ReminderTime.time(hour, on: noon, calendar: calendar)
    }

    public func adding(days: Int) -> DueDay {
        let utc = TimeZone.gmt
        guard let noon = time(12, in: utc), let moved = Self.calendar(utc).date(byAdding: .day, value: days, to: noon) else { return self }
        return DueDay(moved, timeZone: utc)
    }

    public static func < (lhs: DueDay, rhs: DueDay) -> Bool { (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day) }

    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

extension DueDay {
    /// "Today", "Tomorrow", "Yesterday" or the date, in the person's language and calendar.
    public func title(today: DueDay, locale: Locale = .autoupdatingCurrent) -> String {
        switch self {
        case today: return coreString("Today")
        case today.adding(days: 1): return coreString("Tomorrow")
        case today.adding(days: -1): return coreString("Yesterday")
        default:
            guard let noon = time(12, in: .gmt) else { return wire }
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.timeZone = .gmt
            formatter.setLocalizedDateFormatFromTemplate(year == today.year ? "EEEMMMd" : "yMMMd")
            return formatter.string(from: noon)
        }
    }

    /// `title`, or "Overdue: Dec 20" once an open to-do's day has passed.
    public func title(today: DueDay, isDone: Bool, locale: Locale = .autoupdatingCurrent) -> String {
        let title = title(today: today, locale: locale)
        return self < today && !isDone ? coreString("Overdue: \(title)") : title
    }
}

extension ListModule.Item {
    /// The due date, when it is a day that exists.
    public var dueDay: DueDay? { due.flatMap { DueDay(wire: $0) } }
}

extension ListModule.State {
    /// Every client ignores a due date from anyone but the list's or the item's creator.
    public func canSetDue(_ item: ListModule.Item, as user: UserID?) -> Bool {
        guard let user, !isClosed else { return false }
        return user == creator || user == item.creator
    }
}

/// An open to-do with a due date that is the reader's to do.
public struct DueTodo: Sendable, Equatable, Identifiable {
    public let room: RoomID
    /// The list's root event.
    public let list: EventID
    public let listTitle: String
    public let item: ListModule.Item
    public let day: DueDay

    public var id: String { "\(list.rawValue)/\(item.id)" }

    public init(room: RoomID, list: EventID, listTitle: String, item: ListModule.Item, day: DueDay) {
        self.room = room
        self.list = list
        self.listTitle = listTitle
        self.item = item
        self.day = day
    }

    /// The hour a due to-do is reminded of.
    public static let reminderHour = 9

    /// 9:00 on its day, wherever the phone is then; not worth showing once that day is over.
    /// The day is part of the key: a to-do moved to another day while its notification is still shown makes a new one.
    public func reminder(timeZone: TimeZone) -> LocalReminder? {
        guard let fireAt = day.time(Self.reminderHour, in: timeZone) else { return nil }
        return LocalReminder(kind: .todo, key: "\(id)@\(day.wire)", room: room, event: list, fireAt: fireAt, expiresAt: day.adding(days: 1).time(in: timeZone),
                             followsTimeZone: true, content: .todo(text: item.text, list: listTitle))
    }
}

extension ListCollection {
    /// `me`'s open to-dos with a due date, soonest first: the ones assigned to `me`, and the unassigned ones `me` wrote.
    public static func dueTodos(_ entries: [Entry], me: UserID) -> [DueTodo] {
        entries.flatMap { entry -> [DueTodo] in
            guard case .list(let state) = entry.object, !state.isClosed else { return [] }
            return state.items.compactMap { item in
                guard !item.isChecked, item.assignee == me || (item.assignee == nil && item.creator == me), let day = item.dueDay else { return nil }
                return DueTodo(room: entry.room, list: entry.id, listTitle: state.title, item: item, day: day)
            }
        }
        .sorted { ($0.day, $0.listTitle, $0.id) < ($1.day, $1.listTitle, $1.id) }
    }
}
