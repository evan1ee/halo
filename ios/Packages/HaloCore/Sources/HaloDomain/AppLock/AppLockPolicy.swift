import Foundation

/// How long Halo stays open after it left the screen before App Lock asks again (M20-15, D147).
public enum AppLockDelay: String, CaseIterable, Sendable, Codable, Equatable, Identifiable {
    case immediately
    case oneMinute
    case fiveMinutes
    case fifteenMinutes
    case oneHour

    /// The delay a new App Lock starts with.
    public static let `default`: AppLockDelay = .oneMinute

    public var id: String { rawValue }

    public var seconds: TimeInterval {
        switch self {
        case .immediately: 0
        case .oneMinute: 60
        case .fiveMinutes: 5 * 60
        case .fifteenMinutes: 15 * 60
        case .oneHour: 60 * 60
        }
    }

    public var title: String {
        switch self {
        case .immediately: coreString("Immediately")
        case .oneMinute: coreString("1 minute")
        case .fiveMinutes: coreString("5 minutes")
        case .fifteenMinutes: coreString("15 minutes")
        case .oneHour: coreString("1 hour")
        }
    }
}

/// A moment read from two clocks at once. The wall clock follows the date and time the person can set; the monotonic clock
/// counts the time since the device started, asleep or awake, and can't be set. Together they can't be fooled by changing the
/// date (D147).
public struct AppLockStamp: Sendable, Equatable, Codable {
    /// Seconds since 1970 on the wall clock.
    public let wall: TimeInterval
    /// Seconds since the device started on the monotonic clock (it counts sleep and restarts from zero after a restart).
    public let monotonic: TimeInterval

    public init(wall: TimeInterval, monotonic: TimeInterval) {
        self.wall = wall
        self.monotonic = monotonic
    }

    /// Whether `delay` has run out between `self` (when Halo left the screen) and `now`: the monotonic clock says so, the wall
    /// clock says so, or the monotonic clock is *behind* the stamp, which only a restart explains. A wall clock set backwards
    /// proves nothing and is ignored; one set forwards locks, the safe way round.
    public func hasExpired(_ delay: AppLockDelay, at now: AppLockStamp) -> Bool {
        if now.monotonic < monotonic { return true }
        return now.monotonic - monotonic >= delay.seconds || now.wall - wall >= delay.seconds
    }
}

/// App Lock's state machine (M20-15, D147): when Halo is locked, given what happened to it. Pure value type: the clock comes in
/// as `AppLockStamp`s, so nothing here reads the time, authenticates or touches storage. `AppLockCoordinator` feeds it events
/// and stores `backgroundedAt`.
public struct AppLockPolicy: Sendable, Equatable {
    public private(set) var isEnabled: Bool
    public private(set) var delay: AppLockDelay
    public private(set) var isLocked: Bool
    /// When Halo went to the background and hasn't been back since; `nil` while it's in front. Kept across a restart of the
    /// process so a Halo that iOS ended in the background still honours the delay.
    public private(set) var backgroundedAt: AppLockStamp?

    /// The state at process start. A cold start is locked unless the delay hasn't run out since Halo last went to the
    /// background: no stamp (a first launch, a crash or a restart while in front) always locks.
    public init(isEnabled: Bool, delay: AppLockDelay, backgroundedAt: AppLockStamp?, now: AppLockStamp) {
        self.isEnabled = isEnabled
        self.delay = delay
        self.backgroundedAt = isEnabled ? backgroundedAt : nil
        isLocked = isEnabled && (backgroundedAt?.hasExpired(delay, at: now) ?? true)
    }

    /// Halo left the screen for good (scene phase `.background`). Starts the delay unless it already runs or Halo is locked.
    public mutating func didEnterBackground(at now: AppLockStamp) {
        guard isEnabled else { return }
        backgroundedAt = isLocked ? nil : (backgroundedAt ?? now)
    }

    /// Halo is in front again (scene phase `.active`). After a stay in the background the delay decides; a pause that wasn't
    /// the background (Control Centre, the Face ID sheet) leaves everything as it was.
    public mutating func didBecomeActive(at now: AppLockStamp) {
        guard isEnabled else { return }
        if let stamp = backgroundedAt {
            if stamp.hasExpired(delay, at: now) { isLocked = true }
            backgroundedAt = nil
        }
    }

    /// The person proved who they are.
    public mutating func unlock() {
        isLocked = false
        backgroundedAt = nil
    }

    /// App Lock was turned on (after authenticating) or off (after authenticating): never locked at that moment.
    public mutating func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        isLocked = false
        backgroundedAt = nil
    }

    public mutating func setDelay(_ delay: AppLockDelay) {
        self.delay = delay
    }
}
