import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

/// Which device starts an emoji comparison, and what a repeated report of the emoji does. That two devices then finish is
/// checked against a real server: `infra/test/run.sh redecryption verificationsFinish`.
@Suite("Verification start", .timeLimit(.minutes(1)))
struct VerificationStartTests {
    private let controller = FakeController()
    private let timer = ManualTimer()
    private let port: MatrixEncryptionPort

    init() {
        let controller = controller, timer = timer
        port = MatrixEncryptionPort(
            session: MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-sas-\(UUID().uuidString)")),
            sleep: { try await timer.sleep($0) }, makeController: { () async throws(HaloError) in controller })
    }

    @Test("The device that accepts leaves the start to the one that asked, so two starts can't replace each other")
    func accepterDoesNotStart() async throws {
        try await port.acceptVerificationRequest()
        #expect(await timer.started() == MatrixEncryptionPort.startGrace)
        #expect(controller.starts == 0)
        #expect(await phase() == .startingSAS)

        controller.delegate?.didStartSasVerification()
        #expect(await timer.ended() == .cancelled)
        #expect(controller.starts == 0)
    }

    @Test("When the other device never starts, the one that accepted does")
    func accepterStartsLate() async throws {
        try await port.acceptVerificationRequest()
        _ = await timer.started()
        timer.fire()
        await controller.started()
        #expect(controller.starts == 1)
    }

    @Test("Cancelling ends the wait, so nothing is started afterwards")
    func cancelled() async throws {
        try await port.acceptVerificationRequest()
        _ = await timer.started()
        try await port.cancelVerification()
        #expect(await timer.ended() == .cancelled)
        #expect(controller.starts == 0)
    }

    @Test("A request that ends while it is being accepted stays ended, and nothing is started", arguments: [true, false])
    func endedWhileAccepting(declinedHere: Bool) async throws {
        let port = port
        try await port.cancelVerification()  // only to connect the delegate
        let phases = port.verificationPhases()
        controller.delegate?.didReceiveVerificationRequest(details: SessionVerificationRequestDetails(
            senderProfile: MatrixRustSDK.UserProfile(userId: "@ann:example.org", displayName: nil, avatarUrl: nil, status: nil, call: nil),
            flowId: "flow", deviceId: "OTHER", deviceDisplayName: nil, firstSeenTimestamp: 0))
        for await phase in phases { if case .incomingRequest = phase { break } }

        controller.whileAccepting = { delegate in
            if declinedHere { try? await port.cancelVerification() } else { delegate?.didCancel() }
        }
        try await port.acceptVerificationRequest()
        #expect(await phase() == (declinedHere ? .idle : .cancelled(reason: nil)))
        #expect(controller.starts == 0)
    }

    @Test("The device that asked starts as soon as its request is accepted")
    func requesterStarts() async throws {
        try await port.acceptVerificationRequest()  // only to connect the delegate
        controller.delegate?.didAcceptVerificationRequest()
        await controller.started()
        #expect(controller.starts == 1)
    }

    @Test("While an approval is taken the same numbers aren't asked again, but different ones are")
    func repeatedWhileApproving() async throws {
        try await port.acceptVerificationRequest()
        controller.delegate?.didReceiveVerificationData(data: .decimals(values: [1, 2, 3]))
        #expect(await phase() == .comparingDecimals([1, 2, 3]))

        controller.whileApproving = { $0?.didReceiveVerificationData(data: .decimals(values: [1, 2, 3])) }
        try await port.approveVerification()
        #expect(await phase() == .waitingForPartnerConfirmation)

        controller.delegate?.didReceiveVerificationData(data: .decimals(values: [1, 2, 3]))
        #expect(await phase() == .comparingDecimals([1, 2, 3]), "the approval didn't count, so the person is asked again")

        controller.whileApproving = { $0?.didReceiveVerificationData(data: .decimals(values: [4, 5, 6])) }
        try await port.approveVerification()
        #expect(await phase() == .comparingDecimals([4, 5, 6]))
        #expect(controller.approvals == 2, "nothing is approved on the person's behalf")
    }

    private func phase() async -> SessionVerificationPhase? {
        for await phase in port.verificationPhases() { return phase }
        return nil
    }
}

/// A sleep that ends when the test says so.
private final class ManualTimer: Sendable {
    enum End { case fired, cancelled }
    private let starts = AsyncStream<Duration>.makeStream(), fires = AsyncStream<Void>.makeStream(), ends = AsyncStream<End>.makeStream()

    func sleep(_ duration: Duration) async throws {
        starts.continuation.yield(duration)
        for await _ in fires.stream { break }
        ends.continuation.yield(Task.isCancelled ? .cancelled : .fired)
        try Task.checkCancellation()
    }

    func fire() { fires.continuation.yield() }
    func started() async -> Duration? { await starts.stream.first { _ in true } }
    func ended() async -> End? { await ends.stream.first { _ in true } }
}

private final class FakeController: SessionVerificationControllerProtocol {
    private struct State {
        var delegate: (any SessionVerificationControllerDelegate)?
        var starts = 0
        var approvals = 0
        var whileApproving: (@Sendable ((any SessionVerificationControllerDelegate)?) -> Void)?
        var whileAccepting: (@Sendable ((any SessionVerificationControllerDelegate)?) async -> Void)?
    }

    private let state = Mutex(State())
    private let startCalls = AsyncStream<Void>.makeStream()

    var delegate: (any SessionVerificationControllerDelegate)? { state.withLock { $0.delegate } }
    var starts: Int { state.withLock { $0.starts } }
    var approvals: Int { state.withLock { $0.approvals } }
    var whileApproving: (@Sendable ((any SessionVerificationControllerDelegate)?) -> Void)? {
        get { state.withLock { $0.whileApproving } }
        set { state.withLock { $0.whileApproving = newValue } }
    }
    var whileAccepting: (@Sendable ((any SessionVerificationControllerDelegate)?) async -> Void)? {
        get { state.withLock { $0.whileAccepting } }
        set { state.withLock { $0.whileAccepting = newValue } }
    }
    func started() async { _ = await startCalls.stream.first { _ in true } }

    func setDelegate(delegate: (any SessionVerificationControllerDelegate)?) { state.withLock { $0.delegate = delegate } }
    func startSasVerification() async throws {
        state.withLock { $0.starts += 1 }
        startCalls.continuation.yield()
    }
    func approveVerification() async throws {
        state.withLock { $0.approvals += 1 }
        whileApproving?(delegate)
    }
    func acceptVerificationRequest() async throws { await whileAccepting?(delegate) }
    func acknowledgeVerificationRequest(senderId: String, flowId: String) async throws {}
    func cancelVerification() async throws {}
    func declineVerification() async throws {}
    func requestDeviceVerification() async throws {}
    func requestUserVerification(userId: String) async throws {}
    func requestCancelInfo() -> SessionVerificationCancelInfo? { nil }
    func sasCancelInfo() -> SessionVerificationCancelInfo? { nil }
}
