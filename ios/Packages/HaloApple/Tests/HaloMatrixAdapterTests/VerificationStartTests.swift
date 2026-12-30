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
    private let client: FakeClient
    private let timer = ManualTimer()
    private let port: MatrixEncryptionPort

    init() {
        let client = FakeClient(controller), timer = timer
        self.client = client
        port = MatrixEncryptionPort(
            session: MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-sas-\(UUID().uuidString)")),
            sleep: { try await timer.sleep($0) }, signedInClient: { () async throws(HaloError) in client })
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

/// When the port starts to hear requests. The SDK has no verification controller before it knows the account's own identity.
/// Against a real server: `infra/test/run.sh redecryption requestAfterFirstSignIn`.
@Suite("Verification requests", .timeLimit(.minutes(1)))
struct VerificationRequestTests {
    @Test("A request is heard once the identity arrives after sign-in")
    func identityAfterSignIn() async throws {
        let client = FakeClient(nil), controller = FakeController()
        let port = port { client }
        let phases = port.verificationPhases()
        await client.failed()

        client.keys.report(.unknown)
        await client.failed()

        client.identityArrives(with: controller)
        await controller.connected()
        controller.delegate?.didReceiveVerificationRequest(details: request)
        #expect(await isAsked(phases))

        let attempts = client.attempts
        client.keys.report(.verified)
        #expect(client.attempts == attempts, "a connected port doesn't ask again")
    }

    @Test("An identity that arrives while an attempt is failing isn't missed")
    func identityDuringAttempt() async throws {
        let client = FakeClient(nil), controller = FakeController()
        client.whileConnecting { client.identityArrives(with: controller) }
        let port = port { client }
        let phases = port.verificationPhases()
        await controller.connected()
        controller.delegate?.didReceiveVerificationRequest(details: request)
        #expect(await isAsked(phases))
        #expect(client.attempts == 2)
    }

    @Test("Following both streams subscribes once")
    func subscribesOnce() async throws {
        let client = FakeClient(nil), controller = FakeController()
        let port = port { client }
        let statuses = port.statuses(), phases = port.verificationPhases()
        client.identityArrives(with: controller)
        await controller.connected()
        for await status in statuses where status.verification == .verified { break }
        #expect(client.keys.subscriptions == 1)
        _ = phases
    }

    @Test("After a sign-out the next account's requests are heard, and nothing of the last one is kept")
    func nextAccount() async throws {
        let old = FakeController(), new = FakeController()
        let first = FakeClient(old), second = FakeClient(nil)
        let current = Mutex(first)
        let port = port { current.withLock { $0 } }
        _ = port.verificationPhases()
        await old.connected()
        old.delegate?.didStartSasVerification()

        current.withLock { $0 = second }
        let phases = port.verificationPhases()
        await second.failed()
        #expect(old.delegate == nil)
        #expect(first.keys.isLeft)
        for await phase in phases where phase == .idle { break }

        second.identityArrives(with: new)
        await new.connected()
        new.delegate?.didReceiveVerificationRequest(details: request)
        #expect(await isAsked(port.verificationPhases()))
    }

    private let request = SessionVerificationRequestDetails(
        senderProfile: MatrixRustSDK.UserProfile(userId: "@ann:example.org", displayName: nil, avatarUrl: nil, status: nil, call: nil),
        flowId: "flow", deviceId: "OTHER", deviceDisplayName: nil, firstSeenTimestamp: 0)

    private func port(_ client: @escaping @Sendable () -> FakeClient) -> MatrixEncryptionPort {
        MatrixEncryptionPort(
            session: MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-sas-\(UUID().uuidString)")),
            sleep: { _ in }, signedInClient: { () async throws(HaloError) in client() })
    }

    private func isAsked(_ phases: AsyncStream<SessionVerificationPhase>) async -> Bool {
        for await phase in phases { if case .incomingRequest = phase { return true } }
        return false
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

private final class FakeController: SessionVerificationController, @unchecked Sendable {
    private struct State {
        var delegate: (any SessionVerificationControllerDelegate)?
        var starts = 0
        var approvals = 0
        var whileApproving: (@Sendable ((any SessionVerificationControllerDelegate)?) -> Void)?
        var whileAccepting: (@Sendable ((any SessionVerificationControllerDelegate)?) async -> Void)?
    }

    private let state = Mutex(State())
    private let startCalls = AsyncStream<Void>.makeStream(), connections = AsyncStream<Void>.makeStream()

    init() { super.init(noHandle: NoHandle()) }
    required init(unsafeFromHandle handle: UInt64) { fatalError("not used") }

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

    func connected() async { _ = await connections.stream.first { _ in true } }

    override func setDelegate(delegate: (any SessionVerificationControllerDelegate)?) {
        state.withLock { $0.delegate = delegate }
        if delegate != nil { connections.continuation.yield() }
    }
    override func startSasVerification() async throws {
        state.withLock { $0.starts += 1 }
        startCalls.continuation.yield()
    }
    override func approveVerification() async throws {
        state.withLock { $0.approvals += 1 }
        whileApproving?(delegate)
    }
    override func acceptVerificationRequest() async throws { await whileAccepting?(delegate) }
    override func acknowledgeVerificationRequest(senderId: String, flowId: String) async throws {}
    override func cancelVerification() async throws {}
    override func declineVerification() async throws {}
    override func requestDeviceVerification() async throws {}
    override func requestUserVerification(userId: String) async throws {}
    override func requestCancelInfo() -> SessionVerificationCancelInfo? { nil }
    override func sasCancelInfo() -> SessionVerificationCancelInfo? { nil }
}

/// A signed-in client that, like the SDK's, has no controller until the account's identity is there.
private final class FakeClient: Client, @unchecked Sendable {
    private struct State {
        var controller: FakeController?
        var attempts = 0
        var whileConnecting: (@Sendable () async -> Void)?
    }

    let keys = FakeEncryption()
    private let state: Mutex<State>
    private let failures = AsyncStream<Void>.makeStream()

    init(_ controller: FakeController?) {
        state = Mutex(State(controller: controller))
        super.init(noHandle: NoHandle())
    }
    required init(unsafeFromHandle handle: UInt64) { fatalError("not used") }

    var attempts: Int { state.withLock { $0.attempts } }
    /// Runs once, after the next attempt has looked for the identity.
    func whileConnecting(_ work: @escaping @Sendable () async -> Void) { state.withLock { $0.whileConnecting = work } }
    func failed() async { _ = await failures.stream.first { _ in true } }
    func identityArrives(with controller: FakeController) {
        state.withLock { $0.controller = controller }
        keys.report(.verified)
    }

    override func encryption() -> Encryption { keys }
    override func getSessionVerificationController() async throws -> SessionVerificationController {
        let (controller, work) = state.withLock { state in
            defer { state.whileConnecting = nil }
            state.attempts += 1
            return (state.controller, state.whileConnecting)
        }
        await work?()
        guard let controller else {
            failures.continuation.yield()
            throw ClientError.Generic(msg: "Failed retrieving user identity", details: nil)
        }
        return controller
    }
}

private final class FakeEncryption: Encryption, @unchecked Sendable {
    private struct State {
        var verification: MatrixRustSDK.VerificationState = .unknown
        var listeners: [any VerificationStateListener] = []
        var handles: [FakeHandle] = []
    }

    private let state = Mutex(State())

    init() { super.init(noHandle: NoHandle()) }
    required init(unsafeFromHandle handle: UInt64) { fatalError("not used") }

    var subscriptions: Int { state.withLock { $0.listeners.count } }
    var isLeft: Bool { state.withLock { !$0.handles.isEmpty && $0.handles.allSatisfy(\.isCancelled) } }
    func report(_ verification: MatrixRustSDK.VerificationState) {
        let listeners = state.withLock { state in
            state.verification = verification
            return state.listeners
        }
        for listener in listeners { listener.onUpdate(status: verification) }
    }

    private func handle() -> TaskHandle {
        let handle = FakeHandle()
        state.withLock { $0.handles.append(handle) }
        return handle
    }

    override func verificationState() -> MatrixRustSDK.VerificationState { state.withLock { $0.verification } }
    override func recoveryState() -> MatrixRustSDK.RecoveryState { .unknown }
    override func backupState() -> MatrixRustSDK.BackupState { .unknown }
    override func verificationStateListener(listener: any VerificationStateListener) -> TaskHandle {
        let current = state.withLock { state in
            state.listeners.append(listener)
            return state.verification
        }
        listener.onUpdate(status: current)
        return handle()
    }
    override func recoveryStateListener(listener: any RecoveryStateListener) -> TaskHandle { handle() }
    override func backupStateListener(listener: any BackupStateListener) -> TaskHandle { handle() }
}

private final class FakeHandle: TaskHandle, @unchecked Sendable {
    private let cancelled = Mutex(false)
    init() { super.init(noHandle: NoHandle()) }
    required init(unsafeFromHandle handle: UInt64) { fatalError("not used") }
    var isCancelled: Bool { cancelled.withLock { $0 } }
    override func cancel() { cancelled.withLock { $0 = true } }
}
