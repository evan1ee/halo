import Foundation
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloPlatform
import UIKit
import UserNotifications

/// Receives the APNs device token and handles notification taps.
final class PushDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Hands the APNs token to every account's pusher.
    @MainActor static var onDeviceToken: (@MainActor (Data) async -> Void)?
    /// Opens a room in the account on screen (set by the root view).
    @MainActor static var onNotificationTap: (@MainActor (NotificationTarget) -> Void)?
    /// Opens a tapped notification's room in its account (`halo_account`), switching to it first when needed.
    @MainActor static var onNotificationOpen: (@MainActor (NotificationTarget, String?) async -> Void)?
    @MainActor static var onBackgroundPush: (@MainActor (String?) async -> UIBackgroundFetchResult)?
    @MainActor static var onNotificationAction: (@MainActor (NotificationAction, String?) async -> Void)?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationActions.register()  // Reply and Mark as read
        return true
    }

    /// Portrait on an iPhone, except while a picture or video fills the screen.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        MediaOrientation.supported(for: UIDevice.current.userInterfaceIdiom)
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in await Self.onDeviceToken?(deviceToken) }
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        let tag = userInfo[PushPayloadKey.account] as? String
        Task { @MainActor in
            let result = await Self.onBackgroundPush?(tag) ?? .noData
            completionHandler(result)
        }
    }

    /// Reminders also show while Halo is in front; a message says itself in the chat list, so its notification stays quiet.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let isReminder = LocalReminder.Kind(identifier: notification.request.identifier) != nil
        completionHandler(isReminder ? [.banner, .list, .sound] : [])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let threadID = response.notification.request.content.threadIdentifier
        let roomRaw = (userInfo["room_id"] as? String) ?? (threadID.isEmpty ? nil : threadID)
        let eventRaw = userInfo["event_id"] as? String
        guard let roomRaw, let room = try? RoomID(roomRaw) else { return completionHandler() }
        let event = eventRaw.flatMap { try? EventID($0) }
        let tag = userInfo[PushPayloadKey.account] as? String
        switch response.actionIdentifier {
        case NotificationActions.reply, NotificationActions.markRead, NotificationActions.reminderDone, NotificationActions.reminderLater:
            // iOS runs Halo in the background for these; the handler must finish before `completionHandler`, or the work is cut off.
            let kind: NotificationAction.Kind = switch response.actionIdentifier {
            case NotificationActions.reply: .reply
            case NotificationActions.reminderDone: .reminderDone
            case NotificationActions.reminderLater: .reminderLater
            default: .markRead
            }
            let action = NotificationAction(
                kind: kind, room: room, event: event, text: (response as? UNTextInputNotificationResponse)?.userText,
                notification: response.notification.request.identifier, date: response.notification.date)
            // `completionHandler` isn't Sendable in UserNotifications; invoked once after handling on MainActor.
            nonisolated(unsafe) let completionHandler = completionHandler
            Task { @MainActor in
                await Self.onNotificationAction?(action, tag)
                completionHandler()
            }
        default:
            let thread = (userInfo[ReminderNotification.threadKey] as? String).flatMap { try? EventID($0) }
            let target = NotificationTarget(room: room, event: event, thread: thread)
            Task { @MainActor in
                await Self.onNotificationOpen?(target, tag)
            }
            completionHandler()
        }
    }
}
