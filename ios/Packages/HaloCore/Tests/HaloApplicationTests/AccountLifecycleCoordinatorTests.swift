import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@Suite("AccountLifecycleCoordinator")
struct AccountLifecycleCoordinatorTests {
    @Test("beginOAuthRegistration passes createAccount flag and completes session")
    func oidcRegistration() async throws {
        let port = FakeSessionPort()
        let url = try #require(URL(string: "https://oidc.example.org"))
        port.addServer("oidc.example.org", ServerDetails(homeserverURL: url, supportsPassword: false, supportsOIDC: true, supportsNativeSlidingSync: true))
        port.addAccount(.init(localpart: "newuser", password: "unused"))
        let coordinator = SessionCoordinator(port: port, keychain: InMemoryKeychain())
        await coordinator.start()
        await coordinator.discover(server: "oidc.example.org")

        let authURL = await coordinator.beginOAuthRegistration()
        #expect(authURL?.absoluteString.contains("prompt=create") == true)
        #expect(port.calls.contains("oauthRegistrationURL"))

        await coordinator.completeOAuth(callbackURL: try #require(URL(string: "one.mbm.halo:/oauth/callback?code=123")))
        if case .ready(let user) = await coordinator.state {
            #expect(user.rawValue == "@newuser:oidc.example.org")
        } else {
            Issue.record("Expected ready state after OIDC registration")
        }
    }

    @Test("adoptRegisteredSession restores, persists, and transitions to ready; rejects already-added accounts")
    func adoptRegisteredSession() async throws {
        let port = FakeSessionPort()
        let keychain = InMemoryKeychain()
        let url = try #require(URL(string: "https://example.org"))
        port.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        let coordinator = SessionCoordinator(port: port, keychain: keychain)
        await coordinator.start()
        await coordinator.discover(server: "example.org")

        let existing = try UserID("@taken:example.org")
        await coordinator.setExcludedAccounts([existing])
        let duplicateSession = StoredSession(userID: existing, deviceID: try DeviceID("DEV1"), payload: Data("p".utf8))
        let rejected = await coordinator.adoptRegisteredSession(duplicateSession)
        #expect(rejected == .unsupported("ACCOUNT_ALREADY_ADDED"))

        let freshUser = try UserID("@fresh:example.org")
        let freshSession = StoredSession(userID: freshUser, deviceID: try DeviceID("DEV2"), payload: Data("fresh".utf8))
        let error = await coordinator.adoptRegisteredSession(freshSession)
        #expect(error == nil)
        #expect(await coordinator.state == .ready(freshUser))
        #expect(try await keychain.read(.accountSession(freshUser)) != nil)
    }

    @Test("completeDeactivation purges local session and keychain without calling server logout")
    func completeDeactivation() async throws {
        let port = FakeSessionPort()
        let keychain = InMemoryKeychain()
        let url = try #require(URL(string: "https://example.org"))
        port.addServer("example.org", ServerDetails(homeserverURL: url, supportsPassword: true, supportsOIDC: false, supportsNativeSlidingSync: true))
        port.addAccount(.init(localpart: "alice", password: "secret"))
        let coordinator = SessionCoordinator(port: port, keychain: keychain)
        await coordinator.start()
        await coordinator.discover(server: "example.org")
        await coordinator.loginPassword(username: "alice", password: "secret")
        let user = try UserID("@alice:example.org")
        #expect(await coordinator.state == .ready(user))

        await coordinator.completeDeactivation()
        #expect(await coordinator.state == .signedOut(failure: nil))
        #expect(port.calls.contains("purgeLocalSession"))
        #expect(!port.calls.contains("logout"))
        #expect(try await keychain.read(.accountSession(user)) == nil)
    }
}
