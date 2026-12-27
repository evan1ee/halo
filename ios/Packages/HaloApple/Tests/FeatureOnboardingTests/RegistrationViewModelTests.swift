import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureOnboarding

@MainActor
@Suite("RegistrationViewModel")
struct RegistrationViewModelTests {
    private let server = ServerDetails(
        homeserverURL: URL(string: "https://example.org")!,
        supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true
    )

    @Test("multi-stage terms + token registration completes and clears secrets")
    func multiStageFlow() async throws {
        let sessionPort = FakeSessionPort()
        sessionPort.addServer("example.org", server)
        let coordinator = SessionCoordinator(port: sessionPort, keychain: InMemoryKeychain())
        await coordinator.start()
        await coordinator.discover(server: "example.org")

        let port = FakeRegistrationPort()
        let term = RegistrationTermDocument(id: "tos", name: "Terms", version: "1", url: try #require(URL(string: "https://example.org/tos")))
        port.setProbeResult(.passwordUIAA(RegistrationChallenge(
            session: "s1",
            flows: [RegistrationFlow(stages: [.terms, .registrationToken])],
            terms: [term]
        )))
        port.enqueueStepResult(.needsStage(RegistrationChallenge(
            session: "s1",
            flows: [RegistrationFlow(stages: [.terms, .registrationToken])],
            completed: [.terms],
            terms: [term]
        )))
        port.enqueueStepResult(.completed(StoredSession(
            userID: try UserID("@alice:example.org"),
            deviceID: try DeviceID("DEV1"),
            payload: Data("tok".utf8)
        )))

        let model = RegistrationViewModel(server: server, port: port, coordinator: coordinator)
        await model.start()
        #expect(model.phase == .credentials)

        model.username = "alice"
        await model.checkUsernameAvailability()
        #expect(model.usernameStatus == .available)

        model.password = "strong-password"
        model.confirmPassword = "strong-password"
        await model.continueFromCredentials()
        #expect(model.phase == .stage(.terms))

        model.acceptedTerms = true
        await model.submitTerms()
        #expect(model.phase == .stage(.registrationToken))

        model.registrationToken = "INVITE-123"
        await model.checkRegistrationToken()
        #expect(model.tokenCheckPassed == true)
        await model.submitRegistrationToken()

        #expect(model.phase == .completed)
        #expect(model.password.isEmpty && model.confirmPassword.isEmpty && model.registrationToken.isEmpty)
        #expect(await coordinator.state == .ready(try UserID("@alice:example.org")))
    }

    @Test("CAPTCHA unsupported stage surfaces honestly without attempting submission")
    func captchaFallback() async {
        let coordinator = SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain())
        let port = FakeRegistrationPort()
        let fallback = URL(string: "https://example.org/register")!
        port.setProbeResult(.requiresUnsupportedStage(stages: ["m.login.recaptcha"], fallbackURL: fallback))
        let model = RegistrationViewModel(server: server, port: port, coordinator: coordinator)
        await model.start()
        #expect(model.phase == .unsupportedStages(["m.login.recaptcha"], fallback))
        #expect(port.submittedRequests.isEmpty)
    }

    @Test("OIDC probe transitions to oidcReady")
    func oidcReady() async {
        let coordinator = SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain())
        let port = FakeRegistrationPort()
        port.setProbeResult(.oidcCreateAccount)
        let model = RegistrationViewModel(server: server, port: port, coordinator: coordinator)
        await model.start()
        #expect(model.phase == .oidcReady)
    }
}
