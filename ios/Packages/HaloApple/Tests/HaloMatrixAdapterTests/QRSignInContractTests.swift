import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment
private let configured = env["HALO_MAS_SERVER"] != nil && env["HALO_MAS_QR_USER"] != nil && env["HALO_MAS_PASSWORD"] != nil

/// QR sign-in between two real sessions against the MAS stack (docs/security/QR_SIGN_IN.md). `HALO_MAS_QR_USER` is a **new** MAS user:
/// its first device creates the account's encryption identity, which is what makes it able to approve others.
@Suite("QR sign-in end to end against MAS", .serialized, .cleansUp,
       .enabled(if: configured, "needs HALO_MAS_SERVER/QR_USER/PASSWORD (infra/dev/README.md)"))
struct QRSignInContractTests {
    private let server = env["HALO_MAS_SERVER"] ?? ""
    private let driver = MASAuthorizationDriver(username: env["HALO_MAS_QR_USER"] ?? "", password: env["HALO_MAS_PASSWORD"] ?? "")

    private struct Device {
        let port: MatrixSessionPort
        let coordinator: SessionCoordinator
        let keychain = InMemoryKeychain()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-qr-\(UUID().uuidString)")

        init() {
            let keychain = keychain
            port = MatrixSessionPort(baseDirectory: directory, persistRefreshedSession: { refreshed in
                if let encoded = try? JSONEncoder().encode(refreshed) { keychain.store(encoded, for: .session) }
            })
            coordinator = SessionCoordinator(port: port, keychain: keychain)
        }

        var stores: [String] { (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [] }
    }

    private func device() async -> Device {
        let device = Device()
        Cleanup.current.add {
            await device.coordinator.logout()
            try? await device.port.logout()
        }
        await device.coordinator.start()
        return device
    }

    @Test("Both directions sign the new device in and verified; wrong digits, a refusal and a cancel leave nothing behind", .timeLimit(.minutes(6)))
    func everyWay() async throws {
        // The signed-in device.
        let old = await device()
        await old.coordinator.discover(server: server)
        guard case .choosingMethod(let details, _) = await old.coordinator.state else { throw ContractViolation("no server") }
        #expect(details.supportsQRSignIn, "the stack hosts the exchange")
        let url = try #require(await old.coordinator.beginOAuth())
        await old.coordinator.completeOAuth(callbackURL: try await driver.authorize(url))
        try await within(seconds: 60) { try await old.port.syncOnce() }
        try await eventually("the first device verified; is HALO_MAS_QR_USER a new user?") { try await old.port.encryption().verificationState() == .verified }
        let link = DeviceLinkCoordinator(port: MatrixDeviceLinkPort(session: old.port, allowsLocalHTTP: true))
        #expect(await link.isSupported())

        // A: the signed-in device shows the code, the new one scans it.
        let scanning = await device()
        async let approving: Void = link.link(.show)
        let shown = try await code(link)
        async let signingIn: Void = scanning.coordinator.signInWithQR(.scan(shown))
        let digits = try await value("the new device's digits") {
            if case .linking(.showingDigits(let digits), _) = await scanning.coordinator.state { digits } else { nil }
        }
        try await eventually("asked for digits") { await link.step == .enteringDigits }
        await link.submitDigits(digits)
        try await approve(link, comparing: scanning.coordinator)
        _ = await (approving, signingIn)
        #expect(await link.step == .done)
        try await expectVerified(scanning)

        // B: the new device shows the code, the signed-in one scans it.
        let showing = await device()
        await showing.coordinator.discover(server: server)
        async let signingIn2: Void = showing.coordinator.signInWithQR(.show)
        let shown2 = try await code(showing.coordinator)
        async let approving2: Void = link.link(.scan(shown2))
        let digits2 = try await value("the signed-in device's digits") {
            if case .showingDigits(let digits) = await link.step { digits } else { nil }
        }
        try await eventually("asked for digits") { if case .linking(.enteringDigits, _) = await showing.coordinator.state { true } else { false } }
        await showing.coordinator.submitQRDigits(digits2)
        try await approve(link, comparing: showing.coordinator)
        _ = await (approving2, signingIn2)
        #expect(await link.step == .done)
        try await expectVerified(showing)

        // Wrong digits end both sides.
        let mistyped = await device()
        await mistyped.coordinator.discover(server: server)
        async let signingIn3: Void = mistyped.coordinator.signInWithQR(.show)
        let shown3 = try await code(mistyped.coordinator)
        async let approving3: Void = link.link(.scan(shown3))
        let digits3 = try await value("digits") { if case .showingDigits(let digits) = await link.step { digits } else { nil } }
        try await eventually("asked for digits") { if case .linking(.enteringDigits, _) = await mistyped.coordinator.state { true } else { false } }
        await mistyped.coordinator.submitQRDigits(digits3 == "11" ? "22" : "11")
        await signingIn3
        #expect(await mistyped.coordinator.state == .linking(.failed(.crypto(.verificationFailed)), server: details))
        await link.cancel()
        await approving3
        try await expectNothingLeft(mistyped)

        // The person says no on the approval page.
        let refused = await device()
        async let approving4: Void = link.link(.show)
        let shown4 = try await code(link)
        async let signingIn4: Void = refused.coordinator.signInWithQR(.scan(shown4))
        let digits4 = try await value("digits") { if case .linking(.showingDigits(let digits), _) = await refused.coordinator.state { digits } else { nil } }
        try await eventually("asked for digits") { await link.step == .enteringDigits }
        await link.submitDigits(digits4)
        try await approve(link, comparing: refused.coordinator, consents: false)
        await signingIn4
        #expect(await refused.coordinator.state == .linking(.failed(.forbidden), server: nil))
        await approving4
        if case .failed = await link.step {} else { Issue.record("the signed-in device should have failed too") }
        try await expectNothingLeft(refused)

        // Cancelled while the code is on screen.
        let cancelled = await device()
        await cancelled.coordinator.discover(server: server)
        async let signingIn5: Void = cancelled.coordinator.signInWithQR(.show)
        _ = try await code(cancelled.coordinator)
        await cancelled.coordinator.cancelQRSignIn()
        await signingIn5
        #expect(await cancelled.coordinator.state == .choosingMethod(details, failure: nil))
        try await expectNothingLeft(cancelled)

        // A code from a device of the same kind says which one is missing.
        await cancelled.coordinator.signInWithQR(.scan(shown2))
        #expect(await cancelled.coordinator.state == .linking(.failed(.invalidInput("QR_OTHER_SIGNED_OUT")), server: details))
        await link.link(.scan(shown))
        #expect(await link.step == .failed(.invalidInput("QR_OTHER_SIGNED_IN")))
        await link.link(.scan(QRSignInCode(bytes: Data("https://example.org".utf8))))
        #expect(await link.step == .failed(.invalidInput("QR_CODE")))
    }

    @Test("A signed-in device that isn't verified can't approve", .timeLimit(.minutes(2)))
    func unverified() async throws {
        let device = await device()
        await device.coordinator.discover(server: server)
        let url = try #require(await device.coordinator.beginOAuth())
        await device.coordinator.completeOAuth(callbackURL: try await driver.authorize(url))
        try await within(seconds: 60) { try await device.port.syncOnce() }
        let link = DeviceLinkCoordinator(port: MatrixDeviceLinkPort(session: device.port, allowsLocalHTTP: true))
        await link.link(.show)
        #expect(await link.step == .failed(.crypto(.unverifiedDevice)))
    }

    // MARK: The person

    private func approve(_ link: DeviceLinkCoordinator, comparing new: SessionCoordinator, consents: Bool = true) async throws {
        let page = try await value("the approval page") { if case .approving(let page, opened: false) = await link.step { page } else { nil } }
        let userCode = try await value("the new device's code") { if case .linking(.waitingForApproval(let code), _) = await new.state { code } else { nil } }
        await link.approvalPageOpened()
        do { try await driver.answerDeviceLink(page, userCode: userCode, consents: consents) } catch {
            try await stop("the approval page: \(error)", link, new)
        }
    }

    /// Fails with the reason and ends both devices' attempts; the test would otherwise wait for them until its time limit.
    private func stop(_ reason: String, _ link: DeviceLinkCoordinator, _ new: SessionCoordinator) async throws {
        Issue.record("\(reason); signed-in device: \(await link.step), new device: \(await new.state)")
        await link.cancel()
        await new.cancelQRSignIn()
        throw ContractViolation(reason)
    }

    private func code(_ link: DeviceLinkCoordinator) async throws -> QRSignInCode {
        try await value("the code") { if case .showingCode(let code) = await link.step { code } else { nil } }
    }

    private func code(_ coordinator: SessionCoordinator) async throws -> QRSignInCode {
        try await value("the code") { if case .linking(.showingCode(let code), _) = await coordinator.state { code } else { nil } }
    }

    // MARK: Checks

    private func expectVerified(_ device: Device) async throws {
        guard case .ready = await device.coordinator.state else {
            Issue.record("not signed in: \(await device.coordinator.state)")
            return
        }
        #expect(try await device.port.encryption().verificationState() == .verified, "verified before the first sync")
        #expect(device.keychain.stored(.session) != nil)
        try await within(seconds: 60) { try await device.port.syncOnce() }
        #expect(try await device.port.encryption().verificationState() == .verified)
        // What was stored is enough for the next launch.
        let stored = try JSONDecoder().decode(StoredSession.self, from: try #require(device.keychain.stored(.session)))
        let relaunched = MatrixSessionPort(baseDirectory: device.directory)
        try await relaunched.restore(stored)
        try await within(seconds: 60) { try await relaunched.syncOnce() }
    }

    private func expectNothingLeft(_ device: Device) async throws {
        #expect(device.keychain.stored(.session) == nil)
        try await eventually("the store erased") { device.stores.isEmpty }
    }

    private func value<T: Sendable>(_ what: String, _ read: @escaping @Sendable () async -> T?) async throws -> T {
        do {
            return try await within(seconds: 45) {
                while true {
                    if let value = await read() { return value }
                    try await Task.sleep(for: .milliseconds(50))
                }
            }
        } catch {
            Issue.record("never happened: \(what)")  // now, not when the attempts still running have ended
            throw ContractViolation("never happened: \(what)")
        }
    }

    private func eventually(_ what: String, _ check: @escaping @Sendable () async throws -> Bool) async throws {
        _ = try await value(what) { (try? await check()) == true ? true : nil }
    }
}
