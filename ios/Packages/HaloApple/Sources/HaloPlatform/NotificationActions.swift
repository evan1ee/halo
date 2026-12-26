import Foundation
import UserNotifications

/// The actions on a notification: the identifiers the notification extension and the app
/// agree on, and the category the app registers.
public enum NotificationActions {
    public static let messageCategory = "one.mbm.halo.message"
    public static let reply = "one.mbm.halo.reply"
    public static let markRead = "one.mbm.halo.mark-read"

    /// A message reminder: Done and one more hour.
    public static let reminderCategory = "one.mbm.halo.reminder"
    public static let reminderDone = "one.mbm.halo.reminder.done"
    public static let reminderLater = "one.mbm.halo.reminder.later"

    /// Reply (typed in the notification) and Mark as read. For a reminder, Done and In 1 hour. None opens the app: iOS runs Halo in the background for them.
    public static func categories() -> Set<UNNotificationCategory> {
        let reply = UNTextInputNotificationAction(
            identifier: reply, title: String(localized: "Reply", bundle: .module), options: [],
            textInputButtonTitle: String(localized: "Send", bundle: .module), textInputPlaceholder: String(localized: "Message", bundle: .module))
        let read = UNNotificationAction(identifier: markRead, title: String(localized: "Mark as read", bundle: .module), options: [])
        let done = UNNotificationAction(identifier: reminderDone, title: String(localized: "Done", bundle: .module), options: [])
        let later = UNNotificationAction(identifier: reminderLater, title: String(localized: "In 1 hour", bundle: .module), options: [])
        return [
            UNNotificationCategory(identifier: messageCategory, actions: [reply, read], intentIdentifiers: [], options: []),
            UNNotificationCategory(identifier: reminderCategory, actions: [done, later], intentIdentifiers: [], options: []),
        ]
    }

    public static func register(_ center: UNUserNotificationCenter = .current()) {
        center.setNotificationCategories(categories())
    }
}
