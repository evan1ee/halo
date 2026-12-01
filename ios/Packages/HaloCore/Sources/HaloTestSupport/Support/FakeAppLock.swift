import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// A device that answers `authenticate` as the test says (M20-15). Answers are used in order; the last one repeats.
public final class FakeAuthenticationPort: AuthenticationPort, Sendable {
    private struct State {
        var hasPasscode: Bool
        var answers: [HaloError?]
        var prompts: [String] = []
        var cursor = 0
    }

    private let state: Mutex<State>

    /// - Parameters:
    ///   - hasPasscode: what `canAuthenticate()` says.
    ///   - answers: `nil` is success, an error is the failure; at least one.
    public init(hasPasscode: Bool = true, answers: [HaloError?] = [nil]) {
        state = Mutex(State(hasPasscode: hasPasscode, answers: answers.isEmpty ? [nil] : answers))
    }

    public func setPasscode(_ hasPasscode: Bool) { state.withLock { $0.hasPasscode = hasPasscode } }

    public func setAnswers(_ answers: [HaloError?]) { state.withLock { $0.answers = answers.isEmpty ? [nil] : answers; $0.cursor = 0 } }

    /// The reasons shown, one per prompt.
    public var prompts: [String] { state.withLock { $0.prompts } }

    public func canAuthenticate() -> Bool { state.withLock { $0.hasPasscode } }

    public func authenticate(reason: String) async throws(HaloError) {
        let answer: HaloError? = state.withLock { state in
            state.prompts.append(reason)
            let index = min(state.cursor, state.answers.count - 1)
            state.cursor += 1
            return state.hasPasscode ? state.answers[index] : .unsupported("NO_PASSCODE")
        }
        if let answer { throw answer }
    }
}

/// A clock the test moves (M20-15).
public final class FakeAppLockClock: AppLockClock, Sendable {
    private let stamp: Mutex<AppLockStamp>

    public init(wall: TimeInterval = 1_000_000, monotonic: TimeInterval = 5_000) {
        stamp = Mutex(AppLockStamp(wall: wall, monotonic: monotonic))
    }

    public func now() -> AppLockStamp { stamp.withLock { $0 } }

    /// Time passes on both clocks.
    public func advance(by seconds: TimeInterval) {
        stamp.withLock { $0 = AppLockStamp(wall: $0.wall + seconds, monotonic: $0.monotonic + seconds) }
    }

    /// Someone sets the date and time: the wall clock jumps, the monotonic clock doesn't.
    public func setWall(_ wall: TimeInterval) {
        stamp.withLock { $0 = AppLockStamp(wall: wall, monotonic: $0.monotonic) }
    }

    /// The device restarted: the monotonic clock starts over.
    public func restart(monotonic: TimeInterval = 3) {
        stamp.withLock { $0 = AppLockStamp(wall: $0.wall, monotonic: monotonic) }
    }
}

/// In-memory `AppLockStatePort`.
public final class FakeAppLockStatePort: AppLockStatePort, Sendable {
    private let stored: Mutex<AppLockStamp?>

    public init(_ initial: AppLockStamp? = nil) { stored = Mutex(initial) }

    public func loadBackgroundedAt() -> AppLockStamp? { stored.withLock { $0 } }
    public func saveBackgroundedAt(_ stamp: AppLockStamp?) { stored.withLock { $0 = stamp } }
}

/// In-memory `AppLockSharedFlagPort`.
public final class FakeAppLockSharedFlag: AppLockSharedFlagPort, Sendable {
    private let flag: Mutex<Bool>

    public init(_ initial: Bool = false) { flag = Mutex(initial) }

    public var isEnabled: Bool { flag.withLock { $0 } }
    public func setEnabled(_ enabled: Bool) { flag.withLock { $0 = enabled } }
}
