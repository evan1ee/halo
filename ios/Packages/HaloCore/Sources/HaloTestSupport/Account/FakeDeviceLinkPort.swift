import HaloDomain
import HaloFoundation
import Synchronization

/// A `DeviceLinkPort` whose new device is played by the test.
public final class FakeDeviceLinkPort: DeviceLinkPort {
    private struct State {
        var supported: Bool
        var attempt: (onStep: @Sendable (QRSignInStep) -> Void, end: CheckedContinuation<Result<Void, HaloError>, Never>)?
        var digitsError: HaloError?
        var approvalError: HaloError?
        var calls: [String] = []
    }

    private let state: Mutex<State>

    public init(supported: Bool = true) { state = Mutex(State(supported: supported)) }

    public var calls: [String] { state.withLock { $0.calls } }
    public var isRunning: Bool { state.withLock { $0.attempt != nil } }
    public func failDigits(with error: HaloError) { state.withLock { $0.digitsError = error } }
    public func failApproval(with error: HaloError) { state.withLock { $0.approvalError = error } }
    public func report(_ step: QRSignInStep) { state.withLock { $0.attempt }?.onStep(step) }
    public func end(_ result: Result<Void, HaloError>) {
        let attempt = state.withLock { state in
            defer { state.attempt = nil }
            return state.attempt
        }
        attempt?.end.resume(returning: result)
    }

    public func isSupported() async -> Bool { state.withLock { $0.supported } }

    public func link(_ method: QRSignInMethod, onStep: @escaping @Sendable (QRSignInStep) -> Void) async throws(HaloError) {
        state.withLock { $0.calls.append("link") }
        try await withCheckedContinuation { end in state.withLock { $0.attempt = (onStep, end) } }.get()
    }

    public func submitDigits(_ digits: UInt8) async throws(HaloError) {
        let error = state.withLock { state in
            state.calls.append("submitDigits(\(digits))")
            return state.digitsError
        }
        if let error { throw error }
    }

    public func approvalPageOpened() async throws(HaloError) {
        let error = state.withLock { state in
            state.calls.append("approvalPageOpened")
            return state.approvalError
        }
        if let error { throw error }
    }

    public func cancel() async {
        state.withLock { $0.calls.append("cancel") }
        end(.failure(.cancelled))
    }
}
