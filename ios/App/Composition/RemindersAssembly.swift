import FeatureTimeline
import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPersistence
import HaloPlatform
import UIKit
import UserNotifications

/// Reminders wiring: the signed-in account's message reminders over `halo.sqlite` and the process's one notification scheduler.
extension AppRoot {
    /// Schedules this account's reminders; nothing while it is signed out.
    var localReminders: AccountReminders {
        AccountReminders(scheduler: services.reminderScheduler) { [accountHash] in accountHash.value }
    }

    func attachReminders(database: HaloDatabase, account: UserID, cipher: FieldCipher?) async {
        let source = MatrixMessageIndexSource(session: matrixSession)
        await reminders.attach(
            store: MessageReminderStore(database: database, account: account, cipher: cipher), scheduler: localReminders,
            recheck: { event, room throws(HaloError) in try await source.recheck(event, in: room) })
    }

    /// What a timeline's "Remind me" needs.
    var reminderEnvironment: TimelineReminderModel.Environment {
        .init(coordinator: reminders, requestAlerts: { await Self.requestAlerts() }, openSettings: {
            guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
            UIApplication.shared.open(url)
        })
    }

    /// Whether notifications can show; the person is asked when they never were.
    static func requestAlerts() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined:
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false  // best-effort: a failure reads as no
            if granted { UIApplication.shared.registerForRemoteNotifications() }
            return granted
        default: return false
        }
    }

    /// Halo runs: the soonest reminders are scheduled again, and what deleted messages said is forgotten.
    func refreshReminders() async {
        await reminders.reload()
        await reminders.forgetDeletedMessages()
    }

    /// Done or In 1 hour on a reminder's notification, with Halo possibly started in the background for it.
    func perform(_ action: NotificationAction, onReminder event: EventID) async -> Bool {
        HaloDatabase.resumeAll()
        defer { if UIApplication.shared.applicationState == .background { HaloDatabase.suspendAll() } }
        for _ in 0..<40 where !reminders.isAvailable {
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return false }
        }
        guard let reminder = reminders.reminder(for: event, in: action.room) else { return reminders.isAvailable }  // finished already
        do {
            if action.kind == .reminderDone {
                try await reminders.remove(event: event, in: action.room)
            } else {
                try await reminders.move(reminder, to: Date().addingTimeInterval(3_600))
            }
            return true
        } catch {
            log.error("A reminder's notification action failed", error: error)
            return false
        }
    }
}

extension AppShell {
    /// What a notification may say follows App Lock: hidden at once for every account; shown again as each open account schedules.
    func appLockChanged() async {
        if services.appLock.isEnabled { await services.reminderScheduler.hideScheduledContent() }
        for root in allScopes {
            await root.reminders.reload()
            await root.dueTodos.reload()
        }
    }
}
