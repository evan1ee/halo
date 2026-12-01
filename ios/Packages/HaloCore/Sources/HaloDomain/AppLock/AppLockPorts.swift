import Foundation
import HaloFoundation

/// Asks the device whether the person holding it is its owner: Face ID or Touch ID, with the device passcode as the fallback
/// (M20-15, D147). Implemented by `HaloPlatform.LocalAuthenticationPort`; faked in `HaloTestSupport`.
public protocol AuthenticationPort: Sendable {
    /// Whether the device can check at all: it has a passcode. Without one nothing could stand behind App Lock.
    func canAuthenticate() -> Bool

    /// Shows the system prompt with `reason` and waits for the answer.
    /// - Throws: `.cancelled` when the person (or the system) dismissed the prompt; `.unsupported("NO_PASSCODE")` when the
    ///   device has no passcode; `.forbidden` when it didn't recognise the person; `.internal` for anything else.
    func authenticate(reason: String) async throws(HaloError)
}

/// What survives a restart of the process: when Halo last went to the background (`AppLockPolicy.backgroundedAt`).
public protocol AppLockStatePort: Sendable {
    func loadBackgroundedAt() -> AppLockStamp?
    func saveBackgroundedAt(_ stamp: AppLockStamp?)
}

/// App Lock's on/off switch as the extensions read it: the widgets and the Share extension can't see Halo's preferences, so the
/// app writes the flag into the App Group (D147). The extensions only read it.
public protocol AppLockSharedFlagPort: Sendable {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool)
}

/// The two clocks `AppLockStamp` is made of. Injected so tests move time without waiting.
public protocol AppLockClock: Sendable {
    func now() -> AppLockStamp
}
