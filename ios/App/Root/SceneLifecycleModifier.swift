import HaloApplication
import HaloPersistence
import HaloPlatform
import SwiftUI
import UIKit
import UserNotifications

/// What starts and stops as Halo comes to the front and leaves it.
struct SceneLifecycleModifier: ViewModifier {
    let root: AppRoot
    let shell: AppShell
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
        .onChange(of: root.appLock.isEnabled) { Task { await shell.appLockChanged() } }
        .onChange(of: root.preferences.remindsOfDueTodos) { Task { for open in shell.allScopes { await open.dueTodos.reload() } } }
        .onChange(of: root.preferences.transcribesVoiceMessages) { Task { for open in shell.allScopes { await open.voiceTranscripts.settingChanged() } } }
        // Sync and periodic read-state auditing run only in the foreground.
        .task(id: scenePhase) {
            switch scenePhase {
            case .active:
                hideMacWindowTitle()
                HaloDatabase.resumeAll()
                await root.setForeground(true)
                await root.readState.reconcile()
                if case .signedIn = root.auth.screen { await root.shareHandoff.refresh() }
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["halo.share.ready"])
                // Focus filter: the system's current filter is the truth; a change missed in the background is caught here.
                root.focus.chats = (try? await HaloFocusFilter.current)?.chats.domain  // best-effort: no Focus filter means all chats
                await root.receipts.flush()
                Task { await root.refreshReminders() }  // asks the server about each message: not in the way of what follows
                Task { await root.scheduledSend.refresh() }
                Task { await root.roomList.refreshSpaces() }  // one joined on another device
                root.emojiStatusDirectory.askAgain()
                Task { await root.emojiStatusDirectory.reconcileOwn() }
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

    /// The Mac's title bar names the app, over a page with no bar of its own. An empty `UIScene.title` falls back to the app's
    /// name, and an iOS app can't link AppKit, so the window's own public `titleVisibility` is set by name. Where a future macOS
    /// has no such property the title just stays.
    private func hideMacWindowTitle() {
        guard ProcessInfo.processInfo.isiOSAppOnMac,
              let application = NSClassFromString("NSApplication") as? NSObject.Type,
              let shared = application.perform(NSSelectorFromString("sharedApplication"))?.takeUnretainedValue() as? NSObject,
              let windows = shared.value(forKey: "windows") as? [NSObject]
        else { return }
        let hidden = 1  // NSWindow.TitleVisibility.hidden
        for window in windows where window.responds(to: NSSelectorFromString("setTitleVisibility:")) {
            window.setValue(hidden, forKey: "titleVisibility")
        }
    }
}
