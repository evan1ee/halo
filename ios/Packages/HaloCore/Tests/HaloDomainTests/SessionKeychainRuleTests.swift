import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("SessionKeychainRule")
struct SessionKeychainRuleTests {
    private let alice = try! UserID("@alice:x.org")
    private let bob = try! UserID("@bob:x.org")
    private func session(_ user: UserID) -> StoredSession { StoredSession(userID: user, deviceID: try! DeviceID("D"), payload: Data()) }

    @Test("an account reads its own item first, then the legacy one, and takes the legacy one only if it is the same account")
    func readOrder() {
        #expect(SessionKeychainRule.readOrder(account: alice) == [.accountSession(alice), .session])
        #expect(SessionKeychainRule.readOrder(account: nil) == [.session])
        #expect(SessionKeychainRule.accepts(session(alice), account: alice))
        #expect(!SessionKeychainRule.accepts(session(bob), account: alice))
        #expect(SessionKeychainRule.accepts(session(bob), account: nil))
    }

    @Test("writes go to the account's item, and to the legacy one only when mirroring")
    func writes() {
        #expect(SessionKeychainRule.writeItems(for: session(alice), mirrorsLegacy: true) == [.accountSession(alice), .session])
        #expect(SessionKeychainRule.writeItems(for: session(alice), mirrorsLegacy: false) == [.accountSession(alice)])
    }

    @Test("a refresh and a sign-out touch the legacy item only when it holds the same account")
    func legacyOwnership() {
        #expect(SessionKeychainRule.refreshMirrorsLegacy(holding: session(alice), session: session(alice)))
        #expect(!SessionKeychainRule.refreshMirrorsLegacy(holding: session(alice), session: session(bob)))
        #expect(!SessionKeychainRule.refreshMirrorsLegacy(holding: nil, session: session(bob)))
        #expect(SessionKeychainRule.deletesLegacy(holding: session(bob), account: bob))
        #expect(!SessionKeychainRule.deletesLegacy(holding: session(alice), account: bob))
    }
}
