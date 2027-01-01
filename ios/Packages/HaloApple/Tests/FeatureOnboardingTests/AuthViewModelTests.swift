import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureOnboarding

@MainActor
@Suite("AuthViewModel")
struct AuthViewModelTests {
    @Test("a wrong password stays on the credentials screen with a message, and keeps the password field so typos can be corrected")
    func wrongPassword() async throws {
        let port = FakeSessionPort()
        let url = try #require(URL(string: "https://example.org"))
        port.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        port.addAccount(.init(localpart: "alice", password: "right"))
        let model = AuthViewModel(coordinator: SessionCoordinator(port: port, keychain: InMemoryKeychain()))

        model.apply(.signedOut(failure: nil))
        #expect(model.screen == .server)
        model.apply(.choosingMethod(ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true), failure: .unauthorized(soft: false)))
        #expect(model.screen == .credentials(host: "example.org", supportsPassword: true, supportsOIDC: false))
        #expect(model.errorMessage?.contains("username or password didn't work") == true)

        model.password = "wrong"
        await model.submitCredentials()
        #expect(model.password == "wrong")
    }

    @Test("a full address finds its server and fills the username; a server alone leaves it empty")
    func addressFindsServer() async throws {
        let port = FakeSessionPort()
        let url = try #require(URL(string: "https://example.org"))
        port.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        for (typed, username) in [(" @alice:example.org ", "alice"), ("example.org", "")] {
            let coordinator = SessionCoordinator(port: port, keychain: InMemoryKeychain())
            let model = AuthViewModel(coordinator: coordinator)
            await model.start()
            for _ in 0..<200 where model.screen != .server { await Task.yield() }
            model.server = typed
            await model.submitServer()
            guard case .choosingMethod(let details, _) = await coordinator.state else {
                Issue.record("\(typed) found no server")
                continue
            }
            for _ in 0..<200 where model.screen != .credentials(host: "example.org", supportsPassword: true, supportsOIDC: false) { await Task.yield() }
            #expect(details.homeserverURL == url && model.username == username)
        }
    }

    @Test("states map to screens; messages never contain server text or raw codes for known errors")
    func mapping() {
        let model = AuthViewModel(coordinator: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()))
        model.apply(.restoreFailed(.storage(.unavailable)))
        #expect(model.screen == .restoreFailed)
        #expect(model.errorMessage?.contains("Unlock") == true)
        model.apply(.signedOut(failure: .unsupported("NO_SLIDING_SYNC")))
        #expect(model.errorMessage?.contains("sync") == true)
        model.apply(.discovering)
        #expect(model.screen == .discovering)
        let oidcDetails = ServerDetails(homeserverURL: URL(string: "https://oidc.example.org")!, supportsPassword: false, supportsOIDC: true, supportsNativeSlidingSync: true)
        model.apply(.choosingMethod(oidcDetails, failure: nil))
        model.apply(.authenticating(oidcDetails))
        #expect(model.screen == .authenticating(host: "oidc.example.org", supportsPassword: false, supportsOIDC: true))
        model.apply(.signingOut)
        #expect(model.screen == .signingOut)
    }

    @Test("a session the server ended isn't blamed on the password, and an unexpected failure shows no code (DESIGN_SYSTEM §12)")
    func endedSessionAndUnexpectedFailure() {
        let model = AuthViewModel(coordinator: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()))
        model.apply(.signedOut(failure: .unauthorized(soft: false)))
        #expect(model.errorMessage == "Your session ended. Sign in again to continue.")
        model.apply(.signedOut(failure: .internal(code: "SDK_GENERIC")))
        #expect(model.errorMessage == "That didn't work. Try again.")
    }

    @Test("someone without an account is sent to the founder's list of providers, over HTTPS (D130)")
    func providerList() {
        #expect(AuthViewModel.providerListURL?.absoluteString == "https://servers.joinmatrix.org/")
    }

    @Test("a new attempt clears the previous error while busy")
    func busyClearsError() {
        let model = AuthViewModel(coordinator: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()))
        model.apply(.signedOut(failure: .invalidInput("SERVER_NAME")))
        #expect(model.errorMessage != nil)
        model.apply(.discovering)
        #expect(model.screen == .discovering && model.errorMessage == nil)
    }

    @Test("the full flow against the fake ends signed in")
    func fullFlow() async throws {
        let port = FakeSessionPort()
        let url = try #require(URL(string: "https://example.org"))
        port.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        port.addAccount(.init(localpart: "alice", password: "right"))
        let model = AuthViewModel(coordinator: SessionCoordinator(port: port, keychain: InMemoryKeychain()))
        await model.start()
        model.server = "example.org"
        await model.submitServer()
        model.username = "alice"
        model.password = "right"
        await model.submitCredentials()
        for _ in 0..<200 where model.screen != .signedIn { await Task.yield() }
        #expect(model.screen == .signedIn)
        #expect(model.password.isEmpty)
    }

    @Test("blank inputs keep submit disabled; naming another server forgets the one found and keeps what was typed")
    func validationAndEditedServer() async throws {
        let port = FakeSessionPort()
        let url = try #require(URL(string: "https://example.org"))
        port.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        let coordinator = SessionCoordinator(port: port, keychain: InMemoryKeychain())
        let model = AuthViewModel(coordinator: coordinator)
        await model.start()
        #expect(model.server == "https://matrix.org" && !model.canSignIn)
        model.server = "   "
        #expect(!model.canSubmitServer)
        model.server = "example.org"
        #expect(model.canSubmitServer)
        await model.submitServer()
        for _ in 0..<200 where model.screen != .credentials(host: "example.org", supportsPassword: true, supportsOIDC: false) { await Task.yield() }
        #expect(model.screen == .credentials(host: "example.org", supportsPassword: true, supportsOIDC: false))
        #expect(!model.canSubmitCredentials)
        model.username = "alice"
        #expect(!model.canSubmitCredentials)
        model.password = "secret"
        #expect(model.canSubmitCredentials)
        await model.serverEdited()
        #expect(await coordinator.state != .signedOut(failure: nil), "the field still names the server that was found")
        model.server = "other.example"
        await model.serverEdited()
        for _ in 0..<200 where model.screen != .server { await Task.yield() }
        #expect(model.screen == .server && model.username == "alice" && model.password == "secret" && model.errorMessage == nil)
    }

    private func passwordServer(_ name: String) throws -> ServerDetails {
        ServerDetails(homeserverURL: try #require(URL(string: "https://\(name)")), supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true)
    }

    @Test("signing in finds the server and signs in with one tap")
    func oneStepSignIn() async throws {
        let port = FakeSessionPort()
        port.addServer("example.org", try passwordServer("example.org"))
        port.addAccount(.init(localpart: "alice", password: "right"))
        let model = AuthViewModel(coordinator: SessionCoordinator(port: port, keychain: InMemoryKeychain()))
        await model.start()
        model.server = "example.org"
        model.username = "alice"
        model.password = "right"
        await model.signIn()
        for _ in 0..<200 where model.screen != .signedIn { await Task.yield() }
        #expect(model.screen == .signedIn && model.password.isEmpty)
    }

    @Test("a full address never sends its password to the default server; a server that was chosen is kept")
    func addressNamesItsServer() async throws {
        for (typed, expected) in [(AuthViewModel.defaultServer, "example.org"), ("other.example", "other.example")] {
            let port = FakeSessionPort()
            port.addServer(AuthViewModel.defaultServer, try passwordServer("matrix.org"))
            port.addServer("example.org", try passwordServer("example.org"))
            port.addServer("other.example", try passwordServer("other.example"))
            let coordinator = SessionCoordinator(port: port, keychain: InMemoryKeychain())
            let model = AuthViewModel(coordinator: coordinator)
            await model.start()
            model.server = typed
            model.username = "@alice:example.org"
            model.password = "secret"
            await model.signIn()
            #expect(model.server == expected)
            guard case .choosingMethod(let details, _) = await coordinator.state else {
                Issue.record("expected a refused sign-in on \(expected)")
                continue
            }
            #expect(details.homeserverURL.host() == expected)
        }
    }

    @Test("a server edited after it was found is looked up again before the password is sent")
    func editedServerIsLookedUpAgain() async throws {
        let port = FakeSessionPort()
        port.addServer("first.example", try passwordServer("first.example"))
        port.addServer("second.example", try passwordServer("second.example"))
        let coordinator = SessionCoordinator(port: port, keychain: InMemoryKeychain())
        let model = AuthViewModel(coordinator: coordinator)
        await model.start()
        model.server = "first.example"
        await model.submitServer()
        model.server = "second.example"
        model.username = "alice"
        model.password = "secret"
        await model.signIn()
        guard case .choosingMethod(let details, _) = await coordinator.state else {
            Issue.record("expected a refused sign-in")
            return
        }
        #expect(details.homeserverURL.host() == "second.example")
    }

    @Test("a server that can't be found keeps the username and password")
    func failedLookupKeepsInput() async throws {
        let model = AuthViewModel(coordinator: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()))
        await model.start()
        model.server = "missing.example"
        model.username = "alice"
        model.password = "secret"
        await model.signIn()
        for _ in 0..<200 where model.errorMessage == nil { await Task.yield() }
        #expect(model.screen == .server && model.errorMessage != nil && model.username == "alice" && model.password == "secret")
    }

    @Test("OIDC login launches web auth presenter, completes callback and reaches signedIn; cancel returns to choosingMethod")
    func oidcSignInAndCancel() async throws {
        let port = FakeSessionPort()
        let url = try #require(URL(string: "https://oidc.example.org"))
        port.addServer("oidc.example.org", ServerDetails(homeserverURL: url, supportsPassword: false, supportsOIDC: true, supportsNativeSlidingSync: true))
        port.addAccount(.init(localpart: "alice", password: "unused"))
        final class Flag { var cancel = true }
        let flag = Flag()
        let model = AuthViewModel(
            coordinator: SessionCoordinator(port: port, keychain: InMemoryKeychain()),
            runWebAuth: { authURL in
                #expect(authURL.absoluteString.contains("oauth/authorize"))
                if flag.cancel { return nil }
                return URL(string: "one.mbm.halo:/oauth/callback?code=abc123")
            })
        await model.start()
        model.server = "oidc.example.org"
        await model.submitServer()
        for _ in 0..<200 where model.screen != .credentials(host: "oidc.example.org", supportsPassword: false, supportsOIDC: true) { await Task.yield() }
        #expect(model.screen == .credentials(host: "oidc.example.org", supportsPassword: false, supportsOIDC: true))

        await model.signInWithOIDC()
        for _ in 0..<200 where model.screen != .credentials(host: "oidc.example.org", supportsPassword: false, supportsOIDC: true) { await Task.yield() }
        #expect(model.screen == .credentials(host: "oidc.example.org", supportsPassword: false, supportsOIDC: true))
        #expect(port.calls.contains("abortOAuth"))

        flag.cancel = false
        await model.signInWithOIDC()
        for _ in 0..<200 where model.screen != .signedIn { await Task.yield() }
        #expect(model.screen == .signedIn)
        #expect(model.password.isEmpty)
    }
}

@MainActor
@Suite("RecoveryViewModel")
struct RecoveryViewModelTests {
    private func model(_ port: FakeEncryptionPort) async throws -> RecoveryViewModel {
        let sessionPort = FakeSessionPort()
        let url = try #require(URL(string: "https://example.org"))
        sessionPort.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        sessionPort.addAccount(.init(localpart: "alice", password: "pw"))
        let session = SessionCoordinator(port: sessionPort, keychain: InMemoryKeychain())
        let model = RecoveryViewModel(coordinator: EncryptionCoordinator(port: port, session: session))
        await model.start()
        await session.start()
        await session.discover(server: "example.org")
        await session.loginPassword(username: "alice", password: "pw")
        return model
    }

    @Test("the banner appears for an unverified device and the key field is cleared on submit")
    func flow() async throws {
        let model = try await model(FakeEncryptionPort(recoveryKey: "right"))
        for _ in 0..<500_000 where !model.needsRecovery { await Task.yield() }
        #expect(model.needsRecovery)

        model.key = "wrong"
        await model.submit()
        for _ in 0..<500_000 where model.errorMessage == nil { await Task.yield() }
        #expect(model.key == "wrong", "failed verification keeps the key so typos can be fixed")
        #expect(model.errorMessage?.contains("doesn't match") == true)

        model.key = "right"
        await model.submit()
        for _ in 0..<500_000 where !model.isVerified { await Task.yield() }
        #expect(model.key.isEmpty && model.isVerified && !model.needsRecovery && model.errorMessage == nil)
    }

    @Test("error messages never echo the key or server text")
    func messages() {
        #expect(!HaloErrorCopy.message(for: .invalidInput("RECOVERY_KEY"), during: .verifyWithRecoveryKey).contains("RECOVERY_KEY"))
        #expect(HaloErrorCopy.message(for: .network(retryable: true), during: .verifyWithRecoveryKey).contains("connection"))
    }

    @Test("replaceRecovery resets the key and immediately recovers the creating device so it ends up verified")
    func replaceRecoveryVerifiesDevice() async throws {
        let port = FakeEncryptionPort(recoveryKey: "old-key", verified: false)
        let model = try await model(port)
        for _ in 0..<500_000 where !model.needsRecovery { await Task.yield() }
        #expect(model.needsRecovery && !model.isVerified)
        let result = await model.replaceRecovery()
        guard case .success(let newKey) = result else {
            Issue.record("expected replaceRecovery to succeed, got \(result)")
            return
        }
        #expect(newKey != "old-key" && !newKey.isEmpty)
        for _ in 0..<500_000 where !model.isVerified { await Task.yield() }
        #expect(model.isVerified && !model.needsRecovery && model.deviceStatus == "Verified" && model.recoveryStatus == "On")
    }

    @Test("interactive SAS emoji verification updates verificationPhase and marks the device verified")
    func sasEmojiVerification() async throws {
        let port = FakeEncryptionPort(recoveryKey: "k", verified: false)
        let model = try await model(port)
        for _ in 0..<500_000 where !model.needsRecovery { await Task.yield() }
        #expect(model.verificationPhase == .idle)

        await model.requestDeviceVerification()
        for _ in 0..<500_000 where model.verificationPhase != .waitingForOtherDevice { await Task.yield() }
        #expect(model.verificationPhase == .waitingForOtherDevice)

        let emojis = [VerificationEmoji(symbol: "🔑", description: "Key"), VerificationEmoji(symbol: "🛡", description: "Shield")]
        port.simulateVerificationPhase(.comparingEmojis(emojis))
        for _ in 0..<500_000 where model.verificationPhase != .comparingEmojis(emojis) { await Task.yield() }
        #expect(model.verificationPhase == .comparingEmojis(emojis))

        await model.approveVerification()
        for _ in 0..<500_000 where model.verificationPhase != .waitingForPartnerConfirmation { await Task.yield() }
        #expect(model.verificationPhase == .waitingForPartnerConfirmation)

        port.simulateVerificationPhase(.verified)
        // The device's status and the verification's phase arrive on separate streams, in either order.
        for _ in 0..<500_000 where !(model.isVerified && model.verificationPhase == .verified) { await Task.yield() }
        #expect(model.isVerified && !model.needsRecovery && model.verificationPhase == .verified)
    }

    @Test("a damaged store shows the reset path with what is lost; any other restore failure keeps the plain retry (AC-REL-5)")
    func damagedStore() throws {
        let model = AuthViewModel(coordinator: SessionCoordinator(port: FakeSessionPort(), keychain: InMemoryKeychain()))
        model.apply(.restoreFailed(.storage(.corrupted)))
        #expect(model.screen == .restoreFailed)
        #expect(model.storeIsDamaged)
        #expect(model.errorMessage == nil)
        model.apply(.restoreFailed(.network(retryable: true)))
        #expect(model.screen == .restoreFailed)
        #expect(!model.storeIsDamaged)
        #expect(model.errorMessage?.contains("Can't reach the server") == true)
    }
}
