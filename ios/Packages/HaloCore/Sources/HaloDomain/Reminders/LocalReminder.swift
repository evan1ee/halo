import Foundation
import HaloFoundation

/// One local notification Halo schedules ahead of time on this device. It is never a push, and says nothing about read state.
public struct LocalReminder: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        case card, message, todo

        /// What the notification's identifier begins with. Released: a changed prefix would orphan reminders already scheduled.
        public var identifierPrefix: String {
            switch self {
            case .card: "card-expiry:"
            case .message: "message-reminder:"
            case .todo: "todo-due:"
            }
        }

        /// The kind a notification identifier belongs to; `nil` for anything that isn't a reminder.
        public init?(identifier: String) {
            guard let kind = Kind.allCases.first(where: { identifier.hasPrefix($0.identifierPrefix) }) else { return nil }
            self = kind
        }
    }

    public enum Content: Sendable, Equatable {
        case card(title: String)
        /// `preview` is `nil` when nothing of the message is kept.
        case message(sender: String?, preview: String?)
        case todo(text: String, list: String)
    }

    public let kind: Kind
    /// Stable for one reminder at one time, so scheduling it again replaces it.
    public let key: String
    public let room: RoomID
    /// The message a tap opens.
    public let event: EventID
    /// The thread that message is in.
    public let threadRoot: EventID?
    public let fireAt: Date
    /// When it isn't worth showing any more; `nil` for never.
    public let expiresAt: Date?
    /// `true`: "9:00" wherever the phone is; `false`: that instant.
    public let followsTimeZone: Bool
    public let content: Content

    public var identifier: String { kind.identifierPrefix + key }

    public init(kind: Kind, key: String, room: RoomID, event: EventID, threadRoot: EventID? = nil, fireAt: Date, expiresAt: Date? = nil, followsTimeZone: Bool = false, content: Content) {
        self.kind = kind
        self.key = key
        self.room = room
        self.event = event
        self.threadRoot = threadRoot
        self.fireAt = fireAt
        self.expiresAt = expiresAt
        self.followsTimeZone = followsTimeZone
        self.content = content
    }
}

/// Which reminders to add and remove so the soonest ones are scheduled. Pure, so the rules don't need a notification centre.
public enum LocalReminderPlan {
    /// iOS keeps 64 pending notifications of an app and drops the rest without saying which; a few are left for other notices.
    public static let limit = 60
    /// One that is later than this behind its time is dropped instead of firing late; one inside it fires at once.
    public static let lateTolerance: TimeInterval = 60

    public struct Scheduled: Sendable, Equatable {
        public let identifier: String
        public let fireAt: Date
        public init(identifier: String, fireAt: Date) {
            self.identifier = identifier
            self.fireAt = fireAt
        }
    }

    public struct Changes: Sendable, Equatable {
        public var add: [LocalReminder] = []
        public var removePending: [String] = []
        /// Shown notifications of reminders that are finished or gone.
        public var removeDelivered: [String] = []
    }

    /// Replaces `account`'s reminders of `kind` with `reminders`; other kinds and accounts only give way to sooner ones.
    /// - Parameter account: the `AccountHash`; `nil` before an account is known.
    public static func replace(
        _ kind: LocalReminder.Kind, with reminders: [LocalReminder], account: String?, pending: [Scheduled], delivered: [String], at now: Date
    ) -> Changes {
        var changes = Changes()
        let shown = Set(delivered)
        var wanted: [String: LocalReminder] = [:]
        for reminder in reminders where reminder.kind == kind { wanted[identifier(reminder, account: account)] = reminder }
        changes.removeDelivered = delivered.filter { owns($0, kind: kind, account: account) && wanted[$0] == nil }

        // One that fired and is still shown isn't added again (a load inside the minute of tolerance would repeat it).
        let candidates = wanted.filter { id, reminder in !shown.contains(id) && isWorthScheduling(reminder, at: now) }
        let others = pending.filter { !owns($0.identifier, kind: kind, account: account) && LocalReminder.Kind(identifier: $0.identifier) != nil }
        let soonest = (others + candidates.map { Scheduled(identifier: $0.key, fireAt: $0.value.fireAt) })
            .sorted { ($0.fireAt, $0.identifier) < ($1.fireAt, $1.identifier) }
            .prefix(limit)
        let kept = Set(soonest.map(\.identifier))
        changes.add = soonest.compactMap { candidates[$0.identifier] }
        changes.removePending = pending.map(\.identifier).filter { LocalReminder.Kind(identifier: $0) != nil && !kept.contains($0) }
        return changes
    }

    static func isWorthScheduling(_ reminder: LocalReminder, at now: Date) -> Bool {
        (reminder.expiresAt.map { $0 > now } ?? true) && reminder.fireAt.timeIntervalSince(now) > -lateTolerance
    }

    /// `card-expiry:<AccountHash>:<key>`: accounts never replace each other's (ADR-0031).
    public static func identifier(_ reminder: LocalReminder, account: String?) -> String {
        reminder.kind.identifierPrefix + (account.map { $0 + ":" } ?? "") + reminder.key
    }

    /// Whether `identifier` is a reminder of `account` (of `kind`, when given), or one from before several accounts.
    public static func owns(_ identifier: String, kind: LocalReminder.Kind? = nil, account: String?) -> Bool {
        guard let found = LocalReminder.Kind(identifier: identifier), kind == nil || kind == found else { return false }
        guard let account else { return true }
        let rest = identifier.dropFirst(found.identifierPrefix.count)
        return rest.hasPrefix(account + ":") || rest.hasPrefix("$")
    }
}
