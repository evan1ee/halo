import Foundation
import HaloDomain
import HaloFoundation
import LocalAuthentication
import WidgetKit

/// Face ID, Touch ID or the device passcode through `LAContext`. `.deviceOwnerAuthentication`, so the passcode
/// is the fallback and a locked-out biometric sensor never locks the person out of Halo.
public struct LocalAuthenticationPort: AuthenticationPort {
    public init() {}

    public func canAuthenticate() -> Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    public func authenticate(reason: String) async throws(HaloError) {
        let context = LAContext()
        var preflight: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &preflight) else {
            throw Self.mapped(preflight)
        }
        do {
            _ = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            throw Self.mapped(error)
        }
    }

    /// `LAError` → `HaloError`: a dismissed prompt is `.cancelled`, a missing passcode `.unsupported("NO_PASSCODE")`, a person the
    /// device didn't recognise `.forbidden`, anything else `.internal` with the code (no text of the system's error).
    static func mapped(_ error: (any Error)?) -> HaloError {
        guard let code = (error as NSError?).flatMap({ $0.domain == LAError.errorDomain ? LAError.Code(rawValue: $0.code) : nil }) else {
            return .internal(code: "LA_UNKNOWN")
        }
        switch code {
        case .userCancel, .appCancel, .systemCancel: return .cancelled
        case .passcodeNotSet: return .unsupported("NO_PASSCODE")
        case .authenticationFailed, .biometryLockout: return .forbidden
        default: return .internal(code: "LA_\(code.rawValue)")
        }
    }
}

/// The wall clock and the monotonic clock that counts the time since the device started, asleep or awake:
/// `CLOCK_MONOTONIC_RAW` is the one that keeps counting in sleep and can't be set.
public struct SystemAppLockClock: AppLockClock {
    public init() {}

    public func now() -> AppLockStamp {
        AppLockStamp(
            wall: Date().timeIntervalSince1970,
            monotonic: TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000)
    }
}

/// When Halo last went to the background, kept in the app's own defaults so it survives the process.
public struct UserDefaultsAppLockStateStore: AppLockStatePort, Sendable {
    /// `@unchecked Sendable` justification: `UserDefaults` is documented by Apple as thread-safe.
    private struct Box: @unchecked Sendable { let defaults: UserDefaults }
    private let box: Box
    public static let wallKey = "halo.appLock.backgroundedWall"
    public static let monotonicKey = "halo.appLock.backgroundedMonotonic"

    public init(defaults: UserDefaults = .standard) { box = Box(defaults: defaults) }

    public func loadBackgroundedAt() -> AppLockStamp? {
        let d = box.defaults
        guard let wall = d.object(forKey: Self.wallKey) as? Double, let monotonic = d.object(forKey: Self.monotonicKey) as? Double else { return nil }
        return AppLockStamp(wall: wall, monotonic: monotonic)
    }

    public func saveBackgroundedAt(_ stamp: AppLockStamp?) {
        let d = box.defaults
        if let stamp {
            d.set(stamp.wall, forKey: Self.wallKey)
            d.set(stamp.monotonic, forKey: Self.monotonicKey)
        } else {
            d.removeObject(forKey: Self.wallKey)
            d.removeObject(forKey: Self.monotonicKey)
        }
    }
}

/// App Lock's on/off flag in the App Group, written by the app and read by the widgets and the Share extension.
/// Turning it on deletes the photos kept for notifications. Turning it on or off reloads the widgets so they stop or start showing chat names at once.
public struct AppLockSharedFlag: AppLockSharedFlagPort, Sendable {
    /// `@unchecked Sendable` justification: `UserDefaults` is documented by Apple as thread-safe.
    private struct Box: @unchecked Sendable { let defaults: UserDefaults? }
    private let box: Box
    private let notificationAvatars: URL?
    public static let key = "appLockEnabled.v1"

    /// - Parameter notificationAvatars: the folder of `NotificationAvatarStore`; only the app, which writes the flag, passes it.
    public init(suiteName: String, notificationAvatars: URL? = nil) {
        box = Box(defaults: UserDefaults(suiteName: suiteName))
        self.notificationAvatars = notificationAvatars
        // Halo may have been killed between turning App Lock on and deleting them.
        if isEnabled { removeAvatars() }
    }

    public var isEnabled: Bool { box.defaults?.bool(forKey: Self.key) ?? false }

    public func setEnabled(_ enabled: Bool) {
        let changed = isEnabled != enabled
        box.defaults?.set(enabled, forKey: Self.key)
        if enabled { removeAvatars() }  // after the flag, which stops new ones from being written
        if changed { WidgetCenter.shared.reloadAllTimelines() }
    }

    private func removeAvatars() {
        if let notificationAvatars { NotificationAvatarStore.removeAll(in: notificationAvatars) }
    }
}
