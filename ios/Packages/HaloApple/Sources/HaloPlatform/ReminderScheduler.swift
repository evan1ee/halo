import Foundation
import HaloDomain
import HaloFoundation
import UserNotifications

/// Every reminder of every account as local notifications: cards that expire (ADR-0030), messages and to-dos. One scheduler for
/// the process, because iOS's limit of pending notifications is one for the app (`LocalReminderPlan`). Only identifiers of
/// reminders are ever touched.
public actor ReminderScheduler {
    private let makeCenter: @Sendable () -> UNUserNotificationCenter
    private let now: @Sendable () -> Date
    private let hidesContent: @Sendable () -> Bool
    private var last: Task<Void, Never>?

    /// - Parameter hidesContent: App Lock is on, so a notification says nothing about what it is for.
    public init(
        hidesContent: @escaping @Sendable () -> Bool,
        center: @escaping @Sendable () -> UNUserNotificationCenter = { .current() }, now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.hidesContent = hidesContent
        makeCenter = center
        self.now = now
    }

    public func replace(_ kind: LocalReminder.Kind, with reminders: [LocalReminder], account: String) async {
        await inTurn { [makeCenter, now, hidesContent] in
            let center = makeCenter(), current = now()
            let pending = await center.pendingNotificationRequests().map(Self.scheduled)
            let delivered = await center.deliveredNotifications().map(\.request.identifier)
            let changes = LocalReminderPlan.replace(kind, with: reminders, account: account, pending: pending, delivered: delivered, at: current)
            if !changes.removePending.isEmpty { center.removePendingNotificationRequests(withIdentifiers: changes.removePending) }
            if !changes.removeDelivered.isEmpty { center.removeDeliveredNotifications(withIdentifiers: changes.removeDelivered) }
            for reminder in changes.add {
                // Same identifier: replaces the earlier one.
                try? await center.add(ReminderNotification.request(for: reminder, account: account, hidesContent: hidesContent(), at: current))  // best-effort: the next replacement schedules it again
            }
        }
    }

    /// Takes back everything scheduled or shown for `account`; `nil` when no account is left on the device. Returns once the
    /// removal has its turn in the queue, so what the next account schedules comes after it; the system's answer isn't waited for.
    public func removeAll(account: String?) {
        enqueue { [makeCenter] in
            let center = makeCenter()
            let pending = await center.pendingNotificationRequests().map(\.identifier).filter { LocalReminderPlan.owns($0, account: account) }
            let delivered = await center.deliveredNotifications().map(\.request.identifier).filter { LocalReminderPlan.owns($0, account: account) }
            center.removePendingNotificationRequests(withIdentifiers: pending)
            center.removeDeliveredNotifications(withIdentifiers: delivered)
        }
    }

    /// App Lock was turned on: what is already scheduled, also for accounts that aren't open, stops saying what it is for.
    public func hideScheduledContent() async {
        await inTurn { [makeCenter] in
            let center = makeCenter()
            for request in await center.pendingNotificationRequests() where LocalReminder.Kind(identifier: request.identifier) != nil {
                do {
                    try await center.add(ReminderNotification.withoutContent(request))
                } catch {
                    center.removePendingNotificationRequests(withIdentifiers: [request.identifier])  // better silent than telling
                }
            }
        }
    }

    /// One change after another: two that read the pending requests at once would undo each other.
    private func inTurn(_ work: @escaping @Sendable () async -> Void) async { await enqueue(work).value }

    @discardableResult
    private func enqueue(_ work: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
        let previous = last
        let task = Task {
            await previous?.value
            await work()
        }
        last = task
        return task
    }

    private static func scheduled(_ request: UNNotificationRequest) -> LocalReminderPlan.Scheduled {
        let next = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
        return .init(identifier: request.identifier, fireAt: next ?? .distantFuture)
    }
}

/// `LocalReminderPort` of one account over the shared scheduler.
public struct AccountReminders: LocalReminderPort {
    private let scheduler: ReminderScheduler
    private let account: @Sendable () -> String?

    /// - Parameter account: the `AccountHash` of the signed-in account; while it is nil (signed out) nothing is scheduled.
    public init(scheduler: ReminderScheduler, account: @escaping @Sendable () -> String?) {
        self.scheduler = scheduler
        self.account = account
    }

    public func replace(_ kind: LocalReminder.Kind, with reminders: [LocalReminder]) async {
        guard let account = account() else { return }
        await scheduler.replace(kind, with: reminders, account: account)
    }
}

/// What a reminder's notification says. It carries `room_id`, `event_id` and the account, the keys the app's tap handler routes by,
/// and no thread identifier: the badge pass removes delivered notifications of threads that need no attention, and a reminder isn't one.
public enum ReminderNotification {
    /// The thread the message is in, for a tap to land there.
    public static let threadKey = "thread_root"

    static func request(for reminder: LocalReminder, account: String, hidesContent: Bool, at now: Date, calendar: Calendar = .current) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        (content.title, content.body) = hidesContent ? hidden : text(reminder)
        content.sound = .default
        var info = ["room_id": reminder.room.rawValue, "event_id": reminder.event.rawValue, PushPayloadKey.account: account]
        info[threadKey] = reminder.threadRoot?.rawValue
        content.userInfo = info
        if reminder.kind == .message { content.categoryIdentifier = NotificationActions.reminderCategory }
        return UNNotificationRequest(
            identifier: LocalReminderPlan.identifier(reminder, account: account), content: content, trigger: trigger(for: reminder, at: now, calendar: calendar))
    }

    static func withoutContent(_ request: UNNotificationRequest) -> UNNotificationRequest {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return request }
        (content.title, content.body) = hidden
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger)
    }

    private static var hidden: (title: String, body: String) {
        ("Halo", String(localized: "Reminder", bundle: .module))  // l10n:exempt: the app's name
    }

    private static func text(_ reminder: LocalReminder) -> (title: String, body: String) {
        switch reminder.content {
        case .card(let title):
            // "Tomorrow" when the reminder is the usual day ahead; "soon" when less than that was left when it was scheduled.
            let ahead = reminder.expiresAt.map { $0.timeIntervalSince(reminder.fireAt) } ?? 0
            let body = ahead >= 23 * 3600
                ? String(localized: "“\(title)” expires tomorrow", bundle: .module)
                : String(localized: "“\(title)” expires soon", bundle: .module)
            return (String(localized: "Card expiring", bundle: .module), body)
        case .message(let sender, let preview):
            let title = String(localized: "Reminder", bundle: .module)
            guard let preview, !preview.isEmpty else { return (title, String(localized: "You asked to be reminded of a message.", bundle: .module)) }
            guard let sender, !sender.isEmpty else { return (title, preview) }
            return (title, String(localized: "\(sender): \(preview)", bundle: .module))
        case .todo(let text, let list):
            let title = String(localized: "To-do due today", bundle: .module)
            return (title, list.isEmpty || list == text ? text : String(localized: "\(text) · \(list)", bundle: .module))
        }
    }

    private static func trigger(for reminder: LocalReminder, at now: Date, calendar: Calendar) -> UNCalendarNotificationTrigger {
        // Already due (inside the tolerance): a couple of seconds from now.
        let fire = max(reminder.fireAt, now.addingTimeInterval(2))
        var parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        // Without a time zone iOS fires at that time of day wherever the phone is then.
        if !reminder.followsTimeZone { parts.insert(.timeZone) }
        return UNCalendarNotificationTrigger(dateMatching: calendar.dateComponents(parts, from: fire), repeats: false)
    }
}
