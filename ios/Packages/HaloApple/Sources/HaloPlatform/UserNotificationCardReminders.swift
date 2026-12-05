import Foundation
import HaloDomain
import HaloFoundation
import UserNotifications

/// `CardReminderPort` over local notifications (ADR-0030, CARDS §5): one reminder per available card that is about to expire, scheduled on
/// this device only. Identifiers are `card-expiry:<root event ID>`, so scheduling again replaces and a card that was used or is gone loses its
/// reminder at the next replacement. Only this port's own identifiers are ever touched.
///
/// With several accounts (ADR-0031) a port belongs to one account: its identifiers are `card-expiry:<AccountHash>:<root event ID>`, and it
/// replaces only its own, so one account's cards never remove another's reminders. A reminder scheduled before several accounts
/// (`card-expiry:$…`) is taken over by the first account that replaces.
///
/// The notification carries `room_id` and `event_id` (the card's root), the keys the app's tap handler already routes to a room. It has no thread
/// identifier: the badge pass removes delivered notifications of threads that need no attention, and a reminder isn't one.
public struct UserNotificationCardReminders: CardReminderPort {
    /// Every identifier this port schedules starts with this.
    public static let identifierPrefix = "card-expiry:"
    /// A reminder that is later than this behind its time is dropped instead of firing late; one inside it fires at once.
    static let lateTolerance: TimeInterval = 60

    private let makeCenter: @Sendable () -> UNUserNotificationCenter
    private let now: @Sendable () -> Date
    private let account: @Sendable () -> String?

    /// - Parameter account: the `AccountHash` of the account whose cards these are; nil before it signed in.
    public init(
        account: @escaping @Sendable () -> String? = { nil },
        center: @escaping @Sendable () -> UNUserNotificationCenter = { .current() }, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.account = account
        makeCenter = center
        self.now = now
    }

    /// The identifier a reminder is scheduled under for `account`.
    static func scheduledIdentifier(_ identifier: String, account: String?) -> String {
        guard let account, identifier.hasPrefix(identifierPrefix) else { return identifier }
        return identifierPrefix + account + ":" + identifier.dropFirst(identifierPrefix.count)
    }

    /// Whether a pending identifier is `account`'s to replace: its own, or one from before several accounts.
    static func owns(_ pending: String, account: String?) -> Bool {
        guard pending.hasPrefix(identifierPrefix) else { return false }
        guard let account else { return true }
        let rest = pending.dropFirst(identifierPrefix.count)
        return rest.hasPrefix(account + ":") || rest.hasPrefix("$")
    }

    public func replaceReminders(_ reminders: [CardReminderRequest]) async {
        let center = makeCenter()
        let current = now()
        let account = account()
        // One that fired and is still shown isn't added again (a load inside the minute of tolerance would repeat it).
        let delivered = Set(await center.deliveredNotifications().map(\.request.identifier))
        let wanted = Self.schedulable(reminders, at: current).filter { !delivered.contains(Self.scheduledIdentifier($0.identifier, account: account)) }
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { Self.owns($0, account: account) }
        let keep = Set(wanted.map { Self.scheduledIdentifier($0.identifier, account: account) })
        let stale = pending.filter { !keep.contains($0) }
        if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        for reminder in wanted {
            // Same identifier: replaces the earlier one.
            try? await center.add(Self.request(for: reminder, at: current, account: account))  // best-effort: a reminder; the next replacement schedules it again
        }
    }

    /// The reminders worth scheduling now: not expired, and not more than a minute past their time.
    static func schedulable(_ reminders: [CardReminderRequest], at now: Date) -> [CardReminderRequest] {
        var seen: Set<String> = []
        return reminders.filter { reminder in
            reminder.identifier.hasPrefix(identifierPrefix) && reminder.expiresAt > now
                && reminder.fireAt.timeIntervalSince(now) > -lateTolerance && seen.insert(reminder.identifier).inserted
        }
    }

    /// Pending reminders of this port that aren't wanted any more.
    static func staleIdentifiers(pending: [String], wanted: [CardReminderRequest]) -> [String] {
        let keep = Set(wanted.map(\.identifier))
        return pending.filter { $0.hasPrefix(identifierPrefix) && !keep.contains($0) }
    }

    static func request(for reminder: CardReminderRequest, at now: Date, account: String? = nil) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Card expiring", bundle: .module)
        // "Tomorrow" when the reminder is the usual day ahead; "soon" when less than that was left when it was scheduled.
        let ahead = reminder.expiresAt.timeIntervalSince(reminder.fireAt)
        content.body = ahead >= 23 * 3600
            ? String(localized: "“\(reminder.title)” expires tomorrow", bundle: .module)
            : String(localized: "“\(reminder.title)” expires soon", bundle: .module)
        content.sound = .default
        var userInfo: [String: String] = ["room_id": reminder.room.rawValue]
        if reminder.identifier.hasPrefix(identifierPrefix) {
            userInfo["event_id"] = String(reminder.identifier.dropFirst(identifierPrefix.count))
        }
        if let account { userInfo["halo_account"] = account }  // a tap opens the account the card is in (ADR-0031)
        content.userInfo = userInfo
        // Already due (inside the tolerance): a couple of seconds from now.
        let fire = max(reminder.fireAt, now.addingTimeInterval(2))
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        return UNNotificationRequest(
            identifier: scheduledIdentifier(reminder.identifier, account: account), content: content, trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }
}
