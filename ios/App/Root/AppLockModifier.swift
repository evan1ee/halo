import HaloApplication
import HaloDesignSystem
import SwiftUI

/// App Lock and the app switcher's cover, over everything Halo shows.
struct AppLockModifier: ViewModifier {
    let root: AppRoot
    @State private var privacyCover = false
    /// App Lock's cover in a window of its own, so an open sheet can't stay readable above it.
    @State private var lockWindow = AppLockWindowPresenter()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    // The order of the scene-phase handlers matters: App Lock decides whether it locks before the cover changes.
    func body(content: Content) -> some View {
        content
        // While locked nothing behind the lock screen can be reached; deep links, notification taps, Siri and shares still
        // set their state and show once Halo is unlocked.
        .disabled(root.appLock.isLocked)
        .accessibilityHidden(root.appLock.isLocked)
        .overlay {
            // Hides the chats in the app switcher's snapshot (with App Lock on, `lockWindow` does it instead, always). Only while leaving (active → inactive → background), not
            // while launching or coming back, and without an icon (founder: "i can see the lock icon during the animation").
            if root.preferences.privacyBlur && !root.appLock.isEnabled && privacyCover {
                Group {
                    if reduceTransparency {
                        HaloColor.bgPrimary
                    } else {
                        Rectangle().fill(.ultraThinMaterial)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .onChange(of: scenePhase, initial: true) {
            if LaunchTrace.isEnabled { LaunchTrace.note("phase:\(scenePhase)") }
            switch scenePhase {
            case .active:
                root.appLock.sceneDidBecomeActive()
                Task { await root.appLock.unlockOnArrival() }
            case .background: root.appLock.sceneDidEnterBackground()
            default: break
            }
        }
        .onChange(of: root.appLock.isEnabled, initial: true) { if root.appLock.isEnabled { lockWindow.prepare() } }
        .onChange(of: appLockCover, initial: true) {
            lockWindow.show(appLockCover, reduceMotion: HaloMotion.systemReduceMotion) { Task { await root.appLock.unlock() } }
        }
        .onChange(of: scenePhase) { old, new in
            switch new {
            case .active: privacyCover = false
            case .background: privacyCover = true
            case .inactive: privacyCover = old == .active  // leaving: cover; launching or returning: none
            @unknown default: break
            }
        }
    }

    /// What App Lock puts over Halo now: the lock screen while locked; with App Lock on, the app switcher's cover while leaving.
    private var appLockCover: AppLockCover {
        // Unlock shows only after the device's own check ended without opening Halo, and only in front: not behind Face ID's
        // panel, not in the app switcher's picture (which is taken once Halo is no longer active).
        if root.appLock.isLocked {
            return .locked(message: root.appLock.message, showsUnlock: root.appLock.offersUnlock && scenePhase == .active)
        }
        return root.appLock.isEnabled && privacyCover ? .privacy : .none
    }
}
