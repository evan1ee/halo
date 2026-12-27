import HaloDomain
import HaloFoundation
import Synchronization

/// Configurable in-memory `AccountDeactivationPort` for unit tests.
public final class FakeAccountDeactivationPort: AccountDeactivationPort {
    private struct State {
        var canDeactivate = true
        var expectedPassword: String?
        var error: HaloError?
        var calls: [(password: String, erase: Bool)] = []
    }

    private let state = Mutex(State())

    public init(canDeactivate: Bool = true, expectedPassword: String? = nil) {
        state.withLock {
            $0.canDeactivate = canDeactivate
            $0.expectedPassword = expectedPassword
        }
    }

    public func setCanDeactivate(_ value: Bool) { state.withLock { $0.canDeactivate = value } }
    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }
    public var calls: [(password: String, erase: Bool)] { state.withLock { $0.calls } }

    public func canDeactivateInApp() async -> Bool {
        state.withLock { $0.canDeactivate }
    }

    public func deactivate(password: String, erase: Bool) async throws(HaloError) {
        let (canDeactivate, expected, error) = state.withLock { state -> (Bool, String?, HaloError?) in
            state.calls.append((password: password, erase: erase))
            return (state.canDeactivate, state.expectedPassword, state.error)
        }
        guard canDeactivate else { throw .unsupported("ACCOUNT_MANAGED_EXTERNALLY") }
        if let error { throw error }
        if let expected, password != expected { throw .invalidInput("CURRENT_PASSWORD") }
    }
}
