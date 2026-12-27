import HaloDomain
import HaloFoundation
import HaloTestSupport
import Observation
import Synchronization
import Testing

@testable import FeatureSettings

@MainActor
@Suite("InviteBlockingModel")
struct InviteBlockingTests {
    /// Answers each call only when the test says so.
    private final class HeldPort: InviteBlockingPort {
        typealias Answer = Result<InviteBlocking, HaloError>
        private struct State {
            var calls: [CheckedContinuation<Answer, Never>] = []
            var waiting: (count: Int, CheckedContinuation<Void, Never>)?
        }
        private let held = Mutex(State())

        private func call() async throws(HaloError) -> InviteBlocking {
            let answer: Answer = await withCheckedContinuation { call in
                let ready = held.withLock { state -> CheckedContinuation<Void, Never>? in
                    state.calls.append(call)
                    guard let waiting = state.waiting, state.calls.count >= waiting.count else { return nil }
                    state.waiting = nil
                    return waiting.1
                }
                ready?.resume()
            }
            return try answer.get()
        }
        func state() async throws(HaloError) -> InviteBlocking { try await call() }
        func setBlocked(_ blocked: Bool) async throws(HaloError) -> InviteBlocking { try await call() }
        func changes() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

        /// Returns once `count` calls wait for an answer.
        func pending(_ count: Int) async {
            await withCheckedContinuation { continuation in
                let now = held.withLock { state in
                    if state.calls.count >= count { return true }
                    state.waiting = (count, continuation)
                    return false
                }
                if now { continuation.resume() }
            }
        }
        func answerFirst(_ answer: Answer) { held.withLock { $0.calls.removeFirst() }.resume(returning: answer) }
    }

    @Test("nothing is claimed until the server answered; an unreachable or unsupporting server never shows a switch")
    func honest() async {
        let port = FakeInviteBlockingPort(.on)
        let model = InviteBlockingModel(port: port)
        #expect(model.status == .checking)
        port.fail(with: .network(retryable: true))
        await model.load()
        #expect(model.status == .unknown)
        await model.set(true)
        #expect(model.status == .unknown && !model.saveFailed, "nothing to switch while unknown")
        port.fail(with: nil)
        await model.load()
        #expect(model.status == .known(.on))
        port.changeElsewhere(to: .unsupported)
        await model.load()
        await model.set(true)
        #expect(model.status == .known(.unsupported))
    }

    @Test("a known setting that can't be read again isn't shown as confirmed any more")
    func goesUnknown() async {
        let port = FakeInviteBlockingPort(.on)
        let model = InviteBlockingModel(port: port)
        await model.load()
        port.fail(with: .network(retryable: true))
        await model.load()
        #expect(model.status == .unknown)
    }

    @Test("switching shows the old value until the server confirmed the new one")
    func waitsForConfirmation() async {
        let port = HeldPort()
        let model = InviteBlockingModel(port: port)
        async let loading: Void = model.load()
        await port.pending(1)
        port.answerFirst(.success(.off))
        await loading
        async let saving: Void = model.set(true)
        await port.pending(1)
        #expect(model.isSaving && model.status == .known(.off))
        port.answerFirst(.success(.on))
        await saving
        #expect(!model.isSaving && model.status == .known(.on) && !model.saveFailed)
    }

    @Test("an answer from before the save is dropped, and the setting is read again after it")
    func lateAnswer() async {
        let port = HeldPort()
        let model = InviteBlockingModel(port: port)
        async let first: Void = model.load()
        await port.pending(1)
        port.answerFirst(.success(.off))
        await first
        async let stale: Void = model.load()
        await port.pending(1)
        async let saving: Void = model.set(true)
        await port.pending(2)
        port.answerFirst(.success(.off))
        await stale
        port.answerFirst(.success(.on))
        await port.pending(1)
        #expect(model.status == .known(.on))
        port.answerFirst(.success(.on))
        await saving
        #expect(model.status == .known(.on))
    }

    @Test("a failed save says so and shows what the server holds")
    func failedSave() async {
        let port = HeldPort()
        let model = InviteBlockingModel(port: port)
        async let loading: Void = model.load()
        await port.pending(1)
        port.answerFirst(.success(.off))
        await loading
        async let saving: Void = model.set(true)
        await port.pending(1)
        port.answerFirst(.failure(.network(retryable: true)))
        await port.pending(1)
        port.answerFirst(.success(.off))
        await saving
        #expect(model.status == .known(.off) && model.saveFailed && !model.isSaving)
    }

    @Test("a change on another device shows up while the page is open")
    func followsOtherDevices() async {
        let port = FakeInviteBlockingPort()
        let model = InviteBlockingModel(port: port)
        let following = Task { await model.follow() }
        await model.until(.known(.off))
        port.changeElsewhere(to: .on)
        await model.until(.known(.on))
        port.changeElsewhere(to: .otherRule)
        await model.until(.known(.otherRule))
        following.cancel()
        await following.value
    }
}

private extension InviteBlockingModel {
    /// Returns once `status` is `expected`, woken by the model's own changes.
    func until(_ expected: Status) async {
        while status != expected {
            await withCheckedContinuation { continuation in
                withObservationTracking { _ = status } onChange: { continuation.resume() }
            }
        }
    }
}
