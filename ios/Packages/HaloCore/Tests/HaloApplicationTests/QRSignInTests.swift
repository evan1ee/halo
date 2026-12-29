import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import HaloApplication

private let code = QRSignInCode(bytes: Data([0x4D, 0x00, 0xFF]))
private let qrServer = ServerDetails(
    homeserverURL: URL(string: "https://halo.localhost")!, supportsPassword: false, supportsOIDC: true, supportsNativeSlidingSync: true, supportsQRSignIn: true)

/// Waits for something another task does, without a clock.
private func until(_ what: String, _ condition: () async -> Bool) async throws {
    for _ in 0..<100_000 {
        if await condition() { return }
        await Task.yield()
    }
    throw ContractViolation("never happened: \(what)")
}

@Suite("QR sign-in on the new device", .timeLimit(.minutes(1)))
struct QRSignInTests {
    private let port = FakeSessionPort()
    private let keychain = InMemoryKeychain()
    private let coordinator: SessionCoordinator

    init() {
        port.addServer("halo.localhost", qrServer)
        coordinator = SessionCoordinator(port: port, keychain: keychain)
    }

    private func session() throws -> StoredSession {
        StoredSession(userID: try UserID("@alice:halo.localhost"), deviceID: try DeviceID("NEW"), payload: Data("qr".utf8))
    }

    private func begin(_ method: QRSignInMethod = .scan(code), discovering: Bool = false) async throws -> Task<Void, Never> {
        await coordinator.start()
        if discovering { await coordinator.discover(server: "halo.localhost") }
        let coordinator = coordinator
        let run = Task { await coordinator.signInWithQR(method) }
        try await until("the attempt starts") { port.isWaitingForQR }
        return run
    }

    @Test("scanning goes through every step in order and is ready only once the session is stored")
    func scan() async throws {
        let run = try await begin()
        for step in [QRSignInStep.showingDigits("07"), .waitingForApproval(userCode: "ABCD"), .syncingKeys] {
            port.reportQR(step)
            try await until("\(step)") { await coordinator.state == .linking(step, server: nil) }
            #expect(keychain.stored(.session) == nil)
        }
        port.endQR(.success(try session()))
        await run.value
        #expect(await coordinator.state == .ready(try session().userID))
        #expect(keychain.stored(.session) != nil)
    }

    @Test("showing a code needs a server that can host the exchange")
    func showNeedsServer() async {
        await coordinator.start()
        await coordinator.signInWithQR(.show)
        #expect(await coordinator.state == .linking(.failed(.unsupported("QR_SIGN_IN")), server: nil))
        #expect(!port.calls.contains("signInWithQR"))
    }

    @Test("only two digits are sent, and only when they are asked for")
    func digits() async throws {
        let run = try await begin(.show, discovering: true)
        await coordinator.submitQRDigits("42")
        #expect(!port.calls.contains("submitQRSignInDigits(42)"), "not asked yet")
        port.reportQR(.enteringDigits)
        try await until("digits asked") { await coordinator.state == .linking(.enteringDigits, server: qrServer) }
        for wrong in ["4", "421", "4a", "٤٢", ""] { await coordinator.submitQRDigits(wrong) }
        #expect(await coordinator.state == .linking(.enteringDigits, server: qrServer))
        await coordinator.submitQRDigits("07")
        #expect(await coordinator.state == .linking(.checkingDigits, server: qrServer))
        #expect(port.calls.last == "submitQRSignInDigits(7)")
        port.endQR(.failure(.crypto(.verificationFailed)))
        await run.value
        #expect(await coordinator.state == .linking(.failed(.crypto(.verificationFailed)), server: qrServer))
        #expect(keychain.stored(.session) == nil)
    }

    @Test("cancelling returns to where it started, and nothing the old attempt still says changes that")
    func cancel() async throws {
        let run = try await begin(.show, discovering: true)
        port.reportQR(.showingCode(code))
        try await until("the code") { await coordinator.state == .linking(.showingCode(code), server: qrServer) }
        await coordinator.cancelQRSignIn()
        await run.value
        #expect(await coordinator.state == .choosingMethod(qrServer, failure: nil))
        #expect(port.calls.last == "cancelQRSignIn")
    }

    @Test("a failure stays until the person tries again")
    func retry() async throws {
        let first = try await begin()
        port.endQR(.failure(.invalidInput("QR_EXPIRED")))
        await first.value
        #expect(await coordinator.state == .linking(.failed(.invalidInput("QR_EXPIRED")), server: nil))
        let coordinator = coordinator
        let second = Task { await coordinator.signInWithQR(.scan(code)) }
        try await until("the second attempt") { port.isWaitingForQR }
        port.endQR(.success(try session()))
        await second.value
        #expect(await coordinator.state == .ready(try session().userID))
    }

    @Test("an account already on this device is signed out again and nothing is stored (ADR-0031)")
    func alreadyAdded() async throws {
        await coordinator.setExcludedAccounts([try session().userID])
        let run = try await begin()
        port.endQR(.success(try session()))
        await run.value
        #expect(await coordinator.state == .linking(.failed(.unsupported("ACCOUNT_ALREADY_ADDED")), server: nil))
        #expect(port.calls.last == "logout")
        #expect(keychain.stored(.session) == nil)
    }
}

@Suite("Approving a new device", .timeLimit(.minutes(1)))
struct DeviceLinkCoordinatorTests {
    private let port = FakeDeviceLinkPort()
    private let coordinator: DeviceLinkCoordinator
    private let page = URL(string: "https://auth.example.org/link?code=ABCD")!

    init() { coordinator = DeviceLinkCoordinator(port: port) }

    private func begin(_ method: QRSignInMethod = .show) async throws -> Task<Void, Never> {
        let coordinator = coordinator
        let run = Task { await coordinator.link(method) }
        try await until("the attempt starts") { port.isRunning }
        return run
    }

    private func report(_ step: QRSignInStep) async throws {
        port.report(step)
        try await until("\(step)") { await coordinator.step == step }
    }

    @Test("nothing goes on before the person went to the approval page, and going again doesn't repeat it")
    func approval() async throws {
        let run = try await begin()
        try await report(.showingCode(code))
        try await report(.enteringDigits)
        await coordinator.submitDigits("12")
        try await report(.approving(page: page, opened: false))
        #expect(!port.calls.contains("approvalPageOpened"))
        #expect(await coordinator.approvalPageOpened())
        #expect(await coordinator.approvalPageOpened(), "going again is fine while it waits")
        #expect(await coordinator.step == .approving(page: page, opened: true))
        #expect(port.calls == ["link", "submitDigits(12)", "approvalPageOpened"])
        try await report(.syncingKeys)
        port.end(.success(()))
        await run.value
        #expect(await coordinator.step == .done)
    }

    @Test("cancelling refuses the new device; a second attempt starts clean")
    func cancel() async throws {
        let run = try await begin()
        try await report(.approving(page: page, opened: false))
        await coordinator.cancel()
        await run.value
        #expect(await coordinator.step == nil)
        #expect(port.calls.last == "cancel")
        let second = try await begin(.scan(code))
        try await report(.showingDigits("34"))
        port.end(.failure(.forbidden))
        await second.value
        #expect(await coordinator.step == .failed(.forbidden))
    }

    @Test("a page isn't opened for an attempt that ended, also when it ends at that moment")
    func approvalTooLate() async throws {
        #expect(await !coordinator.approvalPageOpened(), "nothing runs")
        let run = try await begin()
        try await report(.approving(page: page, opened: false))
        port.failApproval(with: .internal(code: "QR_SEND"))
        #expect(await !coordinator.approvalPageOpened())
        await run.value
        #expect(await coordinator.step == .failed(.internal(code: "QR_SEND")))
        #expect(await !coordinator.approvalPageOpened())
    }

    @Test("digits that can't be sent end the attempt instead of leaving it waiting")
    func digitsFail() async throws {
        let run = try await begin()
        try await report(.enteringDigits)
        port.failDigits(with: .internal(code: "QR_DIGITS"))
        await coordinator.submitDigits("12")
        await run.value
        #expect(await coordinator.step == .failed(.internal(code: "QR_DIGITS")))
        #expect(port.calls.last == "cancel")
    }
}
