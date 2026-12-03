import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import HaloApplication

/// ADR-0031, migration M1 and Q-MA-1: per-account session items next to the legacy one.
@Suite("Session items per account", .timeLimit(.minutes(1)))
struct SessionKeychainMigrationTests {
    private let alice = try! UserID("@alice:halo.localhost")
    private let bob = try! UserID("@bob:halo.localhost")

    private func fixture() -> (FakeSessionPort, InMemoryKeychain) {
        let (port, keychain) = makeSessionFixture()
        port.addAccount(.init(localpart: "bob", password: "battery staple"))
        return (port, keychain)
    }

    private func signIn(_ username: String, _ password: String, port: FakeSessionPort, keychain: InMemoryKeychain, mirrors: Bool = true) async -> SessionCoordinator {
        let coordinator = SessionCoordinator(port: port, keychain: keychain)
        await coordinator.setMirrorsLegacy(mirrors)
        if mirrors { await coordinator.start() } else { await coordinator.startNewAccount() }
        await coordinator.discover(server: "halo.localhost")
        await coordinator.loginPassword(username: username, password: password)
        return coordinator
    }

    private func user(in data: Data?) -> UserID? { data.flatMap(SessionKeychainRule.decode)?.userID }

    @Test("a sign-in writes the account's own item and, for the active account, the legacy one")
    func signInWritesBoth() async {
        let (port, keychain) = fixture()
        _ = await signIn("alice", "correct horse", port: port, keychain: keychain)
        #expect(user(in: keychain.stored(.accountSession(alice))) == alice)
        #expect(user(in: keychain.stored(.session)) == alice)
    }

    @Test("an install from before ADR-0031 (legacy item only) restores without signing in, copies it, and keeps the legacy item (AC-MA-5)")
    func upgradeFromLegacy() async throws {
        let (port, keychain) = fixture()
        _ = await signIn("alice", "correct horse", port: port, keychain: keychain)
        try await keychain.delete(.accountSession(alice))  // as an older build left it
        let relaunched = SessionCoordinator(port: port, keychain: keychain)
        await relaunched.start()
        #expect(await relaunched.state == .ready(alice))
        #expect(await relaunched.account == alice)
        #expect(user(in: keychain.stored(.accountSession(alice))) == alice)
        #expect(user(in: keychain.stored(.session)) == alice)
        #expect(port.calls.filter { $0 == "loginPassword" }.count == 1)
    }

    @Test("an account other than the active one never restores from, overwrites or deletes the legacy item")
    func secondAccountLeavesLegacy() async throws {
        let (port, keychain) = fixture()
        _ = await signIn("alice", "correct horse", port: port, keychain: keychain)
        let second = await signIn("bob", "battery staple", port: port, keychain: keychain, mirrors: false)
        #expect(await second.state == .ready(bob))
        #expect(user(in: keychain.stored(.accountSession(bob))) == bob)
        #expect(user(in: keychain.stored(.session)) == alice)

        await second.logout()
        #expect(keychain.stored(.accountSession(bob)) == nil)
        #expect(user(in: keychain.stored(.session)) == alice)
        #expect(user(in: keychain.stored(.accountSession(alice))) == alice)

        let bobAgain = SessionCoordinator(port: port, keychain: keychain, account: bob)
        await bobAgain.start()
        #expect(await bobAgain.state == .signedOut(failure: nil))  // alice's legacy item is not bob's
    }

    @Test("signing out the active account removes its own and the legacy item")
    func signOutActive() async {
        let (port, keychain) = fixture()
        let coordinator = await signIn("alice", "correct horse", port: port, keychain: keychain)
        await coordinator.logout()
        #expect(keychain.stored(.accountSession(alice)) == nil)
        #expect(keychain.stored(.session) == nil)
    }

    @Test("becoming the active account writes it to the legacy item")
    func activationMirrors() async {
        let (port, keychain) = fixture()
        _ = await signIn("alice", "correct horse", port: port, keychain: keychain)
        let second = await signIn("bob", "battery staple", port: port, keychain: keychain, mirrors: false)
        await second.setMirrorsLegacy(true)
        #expect(user(in: keychain.stored(.session)) == bob)
    }

    @Test("adding an account that is already on the device signs the new device out and writes nothing")
    func alreadyAdded() async throws {
        let (port, keychain) = fixture()
        _ = await signIn("alice", "correct horse", port: port, keychain: keychain)
        let before = keychain.stored(.accountSession(alice))
        let adding = SessionCoordinator(port: port, keychain: keychain)
        await adding.setMirrorsLegacy(false)
        await adding.setExcludedAccounts([alice])
        await adding.startNewAccount()
        await adding.discover(server: "halo.localhost")
        await adding.loginPassword(username: "alice", password: "correct horse")
        #expect(await adding.state == .choosingMethod(devServer, failure: .unsupported("ACCOUNT_ALREADY_ADDED")))
        #expect(keychain.stored(.accountSession(alice)) == before)
        #expect(port.calls.last == "logout")
    }
}
