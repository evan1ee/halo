import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// App Lock for the app: feeds scene-phase events to `AppLockPolicy`, asks the device to authenticate through
/// `AuthenticationPort`, and keeps the preference, the restart-proof stamp and the App Group flag the extensions read in step
/// with the policy. The root view shows the lock screen while `isLocked` and the privacy cover while `isEnabled`.
@MainActor @Observable
public final class AppLockCoordinator {
    private var policy: AppLockPolicy
    public private(set) var isAuthenticating = false
    /// How often App Lock was turned on since launch. Each time deletes the photos kept for notifications.
    public private(set) var timesTurnedOn = 0
    /// One sentence about the last failed check (not a dismissed one); cleared by the next attempt.
    public private(set) var message: String?
    /// Whether the lock screen still asks by itself on this arrival: true at launch and after each stay in the background,
    /// false once it asked (founder 2026-12-03: Face ID opens Halo with no tap).
    private var asksOnArrival = true

    private let preferences: PreferencesStore
    private let authentication: any AuthenticationPort
    private let clock: any AppLockClock
    private let state: any AppLockStatePort
    private let sharedFlag: any AppLockSharedFlagPort

    public init(
        preferences: PreferencesStore,
        authentication: any AuthenticationPort,
        clock: any AppLockClock,
        state: any AppLockStatePort,
        sharedFlag: any AppLockSharedFlagPort
    ) {
        self.preferences = preferences
        self.authentication = authentication
        self.clock = clock
        self.state = state
        self.sharedFlag = sharedFlag
        policy = AppLockPolicy(
            isEnabled: preferences.appLockEnabled, delay: preferences.appLockDelay,
            backgroundedAt: state.loadBackgroundedAt(), now: clock.now())
        if sharedFlag.isEnabled != policy.isEnabled { sharedFlag.setEnabled(policy.isEnabled) }
    }

    public var isEnabled: Bool { policy.isEnabled }
    /// While `true` a lock screen covers everything and nothing behind it may be reached.
    public var isLocked: Bool { policy.isLocked }
    public var delay: AppLockDelay { policy.delay }
    /// Whether the lock screen offers its Unlock button: only once the device's own check on arrival ended without opening Halo
    /// (failed or dismissed). On arrival and while the device checks, the screen only says Halo is locked, so no button shows
    /// behind Face ID's panel or in the app switcher (founder 2026-12-05).
    public var offersUnlock: Bool { policy.isLocked && !isAuthenticating && !asksOnArrival }

    // MARK: Scene phase

    /// Halo went to the background: the delay starts.
    public func sceneDidEnterBackground() {
        policy.didEnterBackground(at: clock.now())
        state.saveBackgroundedAt(policy.backgroundedAt)
        asksOnArrival = true
    }

    /// Halo is in front again: after a stay in the background the delay decides whether it is locked now.
    public func sceneDidBecomeActive() {
        policy.didBecomeActive(at: clock.now())
        state.saveBackgroundedAt(policy.backgroundedAt)
    }

    // MARK: Unlock

    /// Halo is in front behind the lock screen: the device checks once by itself, so Face ID opens Halo without a tap. A failed
    /// or dismissed check leaves the Unlock button, and it doesn't ask by itself again until Halo has been in the background
    /// (the prompt's own inactive/active round trip must not start another prompt).
    public func unlockOnArrival() async {
        guard policy.isLocked, asksOnArrival else { return }
        asksOnArrival = false
        await unlock()
    }

    /// The lock screen's Unlock button: the device checks, and a success opens Halo. A failure keeps it locked and says why,
    /// a dismissed prompt only keeps it locked.
    public func unlock() async {
        guard policy.isLocked, await authenticate(reason: coreString("Unlock Halo")) else { return }
        policy.unlock()
        state.saveBackgroundedAt(nil)
    }

    // MARK: Settings

    /// Turns App Lock on or off after the device authenticated the person. Returns whether the switch moved; when it didn't,
    /// `message` says why unless the prompt was only dismissed. Without a device passcode it stays off and explains.
    @discardableResult
    public func setEnabled(_ enabled: Bool) async -> Bool {
        guard enabled != policy.isEnabled, !isAuthenticating else { return false }
        if enabled, !authentication.canAuthenticate() {
            message = HaloErrorCopy.message(for: .unsupported("NO_PASSCODE"), during: .appLock)
            return false
        }
        let reason = enabled ? coreString("Turn on App Lock") : coreString("Turn off App Lock")
        guard await authenticate(reason: reason) else { return false }
        policy.setEnabled(enabled)
        if enabled { timesTurnedOn += 1 }
        preferences.appLockEnabled = enabled
        sharedFlag.setEnabled(enabled)
        state.saveBackgroundedAt(nil)
        return true
    }

    /// Changes how long Halo may stay in the background. No check: the person already stands behind an unlocked Halo.
    public func setDelay(_ delay: AppLockDelay) {
        policy.setDelay(delay)
        preferences.appLockDelay = delay
    }

    /// Forgets the last message (the Settings row shows it until the next try).
    public func clearMessage() { message = nil }

    private func authenticate(reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        message = nil
        defer { isAuthenticating = false }
        do {
            try await authentication.authenticate(reason: reason)
            return true
        } catch {
            if error != .cancelled { message = HaloErrorCopy.message(for: error, during: .appLock) }
            return false
        }
    }
}
