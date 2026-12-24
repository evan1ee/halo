import HaloApplication
import HaloPersistence
import HaloPlatform
import SwiftUI
import UIKit
import UserNotifications

/// What starts and stops as Halo comes to the front and leaves it.
struct SceneLifecycleModifier: ViewModifier {
    let root: AppRoot
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            // Synchronously clear the shared foreground flag before iOS suspends or terminates the app so the NSE
            // never sees a stale foreground state.
            root.attentionCache.setForeground(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
            root.attentionCache.setForeground(false)
        }
        // Sync and periodic read-state auditing run only in the foreground.
        .task(id: scenePhase) {
            switch scenePhase {
            case .active:
                HaloDatabase.resumeAll()
                await root.setForeground(true)
                await root.readState.reconcile()
                if case .signedIn = root.auth.screen { await root.shareHandoff.refresh() }
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["halo.share.ready"])
                // Focus filter: the system's current filter is the truth; a change missed in the background is caught here.
                root.focus.chats = (try? await HaloFocusFilter.current)?.chats.domain  // best-effort: no Focus filter means all chats
                await root.receipts.flush()
                await root.renewForeground()
                await root.runLifeShareAutomation()
            case .background:
                BackgroundRefreshScheduler.schedule(log: root.log, interval: root.backgroundRefreshInterval)
                let lease = BackgroundTaskLease(name: "halo.receipts.flush", onEnd: { HaloDatabase.suspendAll() })
                defer { lease.end() }
                await root.setForeground(false)
                await root.receipts.flush()
                await root.readState.reconcile()
            case .inactive:
                let lease = BackgroundTaskLease(name: "halo.receipts.flush")
                defer { lease.end() }
                await root.setForeground(false)
                await root.receipts.flush()
            @unknown default:
                await root.setForeground(false)
            }
        }
    }
}
