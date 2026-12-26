import Foundation

/// What the Today widget may know without the phone being unlocked: days, times and whose they are; never a word of a to-do or
/// message. A rebuildable copy of what the app last read, for a process that can't open the search index (ADR-0045).
public struct TodayWidgetRecord: Sendable, Equatable, Codable {
    /// The `AccountHash` of the account it is about.
    public var account: String
    /// The `DueDay.wire` of each open to-do due within `window`, soonest first.
    public var todoDays: [String]
    /// When message reminders fire or fired, within `window`, soonest first.
    public var reminders: [Date]
    /// The Settings switch, so the widget can say how to turn titles on.
    public var wantsTitles: Bool
    /// The `TodayWidgetTitles` that belong to this record; `nil` when there are none.
    public var titlesRevision: String?
    public var updatedAt: Date

    /// How many days ahead are kept: the widget turns the page at midnight by itself for that long.
    public static let window = 7

    public init(account: String, todoDays: [String], reminders: [Date], wantsTitles: Bool, titlesRevision: String?, updatedAt: Date) {
        self.account = account
        self.todoDays = todoDays
        self.reminders = reminders
        self.wantsTitles = wantsTitles
        self.titlesRevision = titlesRevision
        self.updatedAt = updatedAt
    }
}

/// The words of the first to-dos. Kept apart from the record because they come from encrypted chats: this part can't be read
/// while the phone is locked.
public struct TodayWidgetTitles: Sendable, Equatable, Codable {
    public struct Item: Sendable, Equatable, Codable {
        public let day: String
        public let text: String

        public init(day: String, text: String) {
            self.day = day
            self.text = text
        }
    }

    public let revision: String
    public let items: [Item]

    /// As many as the largest widget shows. They are the soonest, so they are also the first to be due on any later day.
    public static let limit = 8
    public static let maximumLength = 120

    public init(revision: String, items: [Item]) {
        self.revision = revision
        self.items = items
    }
}

/// Where the widget's copy lives. Implemented by `HaloPlatform.TodayWidgetStore`; faked in `HaloTestSupport`.
public protocol TodayWidgetPort: Sendable {
    func record() -> TodayWidgetRecord?
    func save(_ record: TodayWidgetRecord)
    /// `nil` also while the phone is locked.
    func titles() -> TodayWidgetTitles?
    /// `false` when they couldn't be written, such as while the phone is locked.
    func save(_ titles: TodayWidgetTitles) -> Bool
    func removeTitles()
    func clear()
    /// Asks the system to draw the widget again.
    func reload()
}

/// What the Today widget shows at one moment. It counts by the rules of `TodayAgenda`, so it agrees with the Today page.
public struct TodayWidgetSnapshot: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public let id: Int
        public let text: String
        public let isOverdue: Bool
    }

    /// Why no titles show although something is due.
    public enum TitlesHidden: Sendable, Equatable {
        case byAppLock, bySetting
        /// They can't be read now: the phone is locked, or Halo couldn't store them.
        case unavailable
    }

    /// To-dos and reminders due by the end of the day.
    public let dueCount: Int
    public let overdueCount: Int
    /// The to-dos among `dueCount`.
    public let dueTodoCount: Int
    /// The due to-dos, the oldest first; at most `TodayWidgetTitles.limit`.
    public let rows: [Row]
    public let titlesHidden: TitlesHidden?
    public let nextReminder: Date?
    /// When the app last wrote the record; `nil` if it never did.
    public let updatedAt: Date?
    private let now: Date
    private let timeZone: TimeZone

    public init(record: TodayWidgetRecord?, titles: TodayWidgetTitles?, appLockEnabled: Bool, now: Date, timeZone: TimeZone = .autoupdatingCurrent) {
        let today = DueDay(now, timeZone: timeZone)
        let todos = (record?.todoDays ?? []).compactMap { DueDay(wire: $0) }.filter { $0 <= today }
        let reminders = (record?.reminders ?? []).map { DueDay($0, timeZone: timeZone) }.filter { $0 <= today }
        dueTodoCount = todos.count
        dueCount = todos.count + reminders.count
        overdueCount = (todos + reminders).count { $0 < today }
        nextReminder = record?.reminders.filter { $0 > now }.min()
        updatedAt = record?.updatedAt
        self.now = now
        self.timeZone = timeZone

        let matching = titles.flatMap { $0.revision == record?.titlesRevision ? $0 : nil }
        if appLockEnabled {
            titlesHidden = .byAppLock
        } else if record?.wantsTitles == false {
            titlesHidden = .bySetting
        } else {
            titlesHidden = matching == nil ? .unavailable : nil
        }
        rows = titlesHidden != nil ? [] : (matching?.items ?? []).enumerated().compactMap { index, item in
            guard let day = DueDay(wire: item.day), day <= today else { return nil }
            return Row(id: index, text: item.text, isOverdue: day < today)
        }
    }

    public var countText: String { updatedAt == nil ? "—" : (dueCount > 99 ? "99+" : "\(dueCount)") }

    public var isStale: Bool { updatedAt.map { UnreadWidgetSnapshot.isStale($0, at: now) } ?? false }

    /// One sentence for the small sizes and VoiceOver.
    public var summary: String {
        guard updatedAt != nil else { return coreString("Open Halo to see what's due.") }
        if dueCount == 0 { return coreString("Nothing due today.") }
        return overdueCount == 0 ? coreString("\(dueCount) due today.") : coreString("\(dueCount) due, \(overdueCount) overdue.")
    }

    /// "7:00 PM", or "Tomorrow · 9:00 AM" on another day. Relative to this snapshot's moment, not the clock: the system draws
    /// tomorrow's picture today.
    public func time(_ date: Date, locale: Locale = .autoupdatingCurrent) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        let time = formatter.string(from: date)
        let day = DueDay(date, timeZone: timeZone), today = DueDay(now, timeZone: timeZone)
        return day == today ? time : "\(day.title(today: today, locale: locale)) · \(time)"
    }

    /// The most pictures prepared at once.
    static let maximumMoments = 24

    /// `now`, and each later moment at which the picture changes without new data: a midnight, a reminder that fires, and when the
    /// record gets old. Preparing them together keeps the titles through a midnight at which the phone is locked.
    public static func moments(for record: TodayWidgetRecord?, from now: Date, timeZone: TimeZone = .autoupdatingCurrent) -> [Date] {
        guard let record else { return [now] }
        let today = DueDay(now, timeZone: timeZone)
        let midnights = (1...TodayWidgetRecord.window).compactMap { today.adding(days: $0).time(in: timeZone) }
        let stale = record.updatedAt.addingTimeInterval(UnreadWidgetSnapshot.staleAfter + 1)
        let later = Set(midnights + record.reminders + [stale]).filter { $0 > now }.sorted()
        return [now] + later.prefix(maximumMoments - 1)
    }
}
