#if DEBUG
import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// Test hooks for App Lock, compiled into Debug builds only (M20-15, D147; docs/testing/TEST_STRATEGY.md §7b). The simulator's
/// Face ID and passcode can't be answered by a UI test, so a launch argument scripts the answers of the device's check:
///
///     -halo.debug.authResult success            every check succeeds (the default of the scripted port)
///     -halo.debug.authResult fail,success       the first check fails, the second succeeds, the last answer repeats
///     -halo.debug.authResult cancel | nopasscode
///     -halo.debug.appLockReset YES              forget App Lock's switch, delay and stamp before the app starts
///
/// `-halo.appLock.enabled YES -halo.appLock.delay immediately` (UserDefaults' argument domain) turn App Lock on for that launch
/// without a trip through Settings. A Release build has none of this: it always asks the real device.
public final class ScriptedAuthenticationPort: AuthenticationPort, Sendable {
    public static let argumentKey = "halo.debug.authResult"
    public static let resetKey = "halo.debug.appLockReset"

    private let answers: [HaloError?]
    private let hasPasscode: Bool
    private let next = Mutex(0)

    /// The scripted port when the launch asks for one, else `nil` (the app uses `LocalAuthenticationPort`).
    public init?(defaults: UserDefaults = .standard) {
        guard let script = defaults.string(forKey: Self.argumentKey) else { return nil }
        let words = script.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        hasPasscode = !words.contains("nopasscode")
        answers = words.map { word in
            switch word {
            case "fail": HaloError.forbidden
            case "cancel": HaloError.cancelled
            case "nopasscode": HaloError.unsupported("NO_PASSCODE")
            default: nil
            }
        }
    }

    public func canAuthenticate() -> Bool { hasPasscode }

    public func authenticate(reason: String) async throws(HaloError) {
        let index = next.withLock { count in
            defer { count += 1 }
            return count
        }
        if let answer = answers[min(index, max(answers.count - 1, 0))] { throw answer }
    }

    /// Removes the stored switch, delay and stamp (and the App Group flag) when the launch says so; call before the preferences are read.
    public static func resetIfRequested(defaults: UserDefaults = .standard, sharedFlag: any AppLockSharedFlagPort) {
        guard defaults.bool(forKey: resetKey) else { return }
        for key in [
            UserDefaultsPreferencesStore.appLockEnabledKey, UserDefaultsPreferencesStore.appLockDelayKey,
            UserDefaultsAppLockStateStore.wallKey, UserDefaultsAppLockStateStore.monotonicKey,
        ] {
            defaults.removeObject(forKey: key)
        }
        sharedFlag.setEnabled(false)
    }
}
#endif
