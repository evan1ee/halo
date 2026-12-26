import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloPlatform
import UserNotifications

extension AppRoot {
    static func pushConfiguration() -> (appID: String, gateway: URL)? {
        guard let appID = Bundle.main.object(forInfoDictionaryKey: "HaloPushAppID") as? String, !appID.isEmpty,
              let raw = Bundle.main.object(forInfoDictionaryKey: "HaloPushGatewayURL") as? String, !raw.isEmpty,
              let gateway = URL(string: raw) else { return nil }
        return (appID, gateway)
    }

    nonisolated func notificationStatus() async -> String {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: String(localized: "On")
        case .denied: String(localized: "Off in iOS Settings")
        case .notDetermined: String(localized: "Not asked yet")
        @unknown default: String(localized: "Unknown")
        }
    }
}

/// Where a tapped notification leads.
struct NotificationTarget: Sendable {
    let room: RoomID
    let event: EventID?
    /// The thread the message is in; `nil` opens the chat.
    var thread: EventID?

    func open(in router: inout ChatsRouter) {
        if let thread { router.openThread(room: room, rootEvent: thread, focus: event) } else { router.openRoom(room, focus: event) }
    }
}

/// An action tapped on a notification.
struct NotificationAction: Sendable {
    enum Kind: Sendable { case reply, markRead, reminderDone, reminderLater }
    let kind: Kind
    let room: RoomID
    var event: EventID?
    let text: String?
    /// The notification's request identifier: an action runs once per notification.
    let notification: String
    let date: Date
}

extension AppRoot {
    /// Does what the notification action asks, with Halo possibly started in the background for it, and says when it didn't work.
    func perform(_ action: NotificationAction) async {
        await begin()
        if action.kind == .reminderDone || action.kind == .reminderLater {
            guard let event = action.event, await !perform(action, onReminder: event) else { return }
            return await tell(String(localized: "Couldn't change the reminder"), body: String(localized: "Open Halo to finish it or move it."), room: action.room)
        }
        let outcome: NotificationActionOutcome
        switch action.kind {
        case .reply:
            outcome = await notificationActions.reply(text: action.text ?? "", to: action.room, notification: action.notification)
        case .markRead:
            outcome = await notificationActions.markRead(room: action.room, at: action.date, notification: action.notification)
        case .reminderDone, .reminderLater:
            return
        }
        switch (action.kind, outcome) {
        case (.reply, .failed):
            await tell(String(localized: "Your reply wasn't sent"), body: String(localized: "Couldn't reach Halo's server. Your message is saved as a draft in the chat: \(action.text ?? "")"), room: action.room)
        case (.markRead, .failed):
            await tell(String(localized: "Couldn't mark as read"), body: String(localized: "Open Halo to read the chat."), room: action.room)
        case (.markRead, .done):
            await clearDelivered(for: action.room)
            _ = await refreshInBackground()  // the badge and the widgets follow the read
        default:
            break
        }
        if outcome == .done || outcome == .queued { await receipts.flush() }
    }

    private func tell(_ title: String, body: String, room: RoomID) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.threadIdentifier = room.rawValue
        var info: [String: String] = ["room_id": room.rawValue]
        info[PushPayloadKey.account] = accountHash.value  // a tap opens this account
        content.userInfo = info
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))  // best-effort: a failed local notice about a failed reply is dropped; the reply failure is already reported
    }

    private func clearDelivered(for room: RoomID) async {
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        let ids = delivered.filter { $0.request.content.threadIdentifier == room.rawValue }.map(\.request.identifier)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}
