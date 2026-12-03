import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloPlatform

@Suite("AttentionCache with several accounts (ADR-0031)")
struct MultiAccountAttentionTests {
    private func suite() -> String { "halo.test.\(UUID().uuidString)" }

    @Test("two accounts keep their own counts; the combined view and the icon add them up")
    func separateAndCombined() throws {
        let suite = suite()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let a = try RoomID("!a:x.org"), shared = try RoomID("!both:x.org"), b = try RoomID("!b:y.org")
        let one = AttentionCache(suiteName: suite, account: "aaaa")
        let two = AttentionCache(suiteName: suite, account: "bbbb")
        one.store(BadgeSnapshot(attentionCounts: [a: 2, shared: 1], evaluatedAt: Date()))
        two.store(BadgeSnapshot(attentionCounts: [b: 4, shared: 3], evaluatedAt: Date()))
        #expect(one.roomCounts() == [a: 2, shared: 1])
        #expect(two.roomCounts() == [b: 4, shared: 3])
        let combined = AttentionCache(suiteName: suite)
        #expect(combined.roomCounts() == [a: 2, shared: 4, b: 4])
        #expect(combined.combinedTotal() == 10)
        #expect(one.combinedTotal() == 10)
        #expect(combined.attentionCount(account: "aaaa") == 3)
        #expect(combined.attentionCount(account: "bbbb") == 7)

        // One account's new evaluation leaves the other's alone.
        one.storeDisplayed([:])
        #expect(two.roomCounts() == [b: 4, shared: 3])
        #expect(combined.combinedTotal() == 7)
    }

    @Test("a removed account's rooms leave the icon and the widgets")
    func removal() throws {
        let suite = suite()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let a = try RoomID("!a:x.org"), b = try RoomID("!b:y.org")
        AttentionCache(suiteName: suite, account: "aaaa").storeDisplayed([a: 1])
        AttentionCache(suiteName: suite, account: "bbbb").storeDisplayed([b: 2])
        AttentionCache(suiteName: suite).removeAccount("bbbb")
        #expect(AttentionCache(suiteName: suite).roomCounts() == [a: 1])
        #expect(AttentionCache(suiteName: suite).accounts() == ["aaaa"])
        #expect(AttentionCache(suiteName: suite, account: "bbbb").roomCounts().isEmpty)
    }

    @Test("the first account takes over the counts and baseline written before several accounts; a second does not")
    func legacyTakeover() throws {
        let suite = suite()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let a = try RoomID("!a:x.org")
        let at = Date(timeIntervalSince1970: 1_700_000_000)
        AttentionCache(suiteName: suite).store(BadgeSnapshot(attentionCounts: [a: 5], evaluatedAt: at))
        let first = AttentionCache(suiteName: suite, account: "aaaa")
        #expect(first.roomCounts() == [a: 5])
        #expect(first.updatedAt() == at)
        #expect(first.baseline().counts == [a: 5])
        let second = AttentionCache(suiteName: suite, account: "bbbb")
        #expect(second.roomCounts().isEmpty)
        #expect(AttentionCache(suiteName: suite).combinedTotal() == 5)
    }

    @Test("an install from before v2 counts: its v1 rooms go to the first account")
    func legacyV1Takeover() throws {
        let suite = suite()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let a = try RoomID("!a:x.org")
        UserDefaults(suiteName: suite)?.set([a.rawValue], forKey: "attentionRooms.v1")
        #expect(AttentionCache(suiteName: suite, account: "aaaa").roomCounts() == [a: 1])
    }

    @Test("the account on screen is in the foreground; one parked behind it is not, so the extension counts its pushes")
    func foregroundPerAccount() {
        let suite = suite()
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let one = AttentionCache(suiteName: suite, account: "aaaa")
        let two = AttentionCache(suiteName: suite, account: "bbbb")
        one.setForeground(true)
        two.setForeground(false)
        #expect(one.isForeground())
        #expect(!two.isForeground())
    }
}

@Suite("ExtensionAccount (ADR-0031)")
struct ExtensionAccountTests {
    private let one: UserID
    private let two: UserID
    private let registry: AccountRegistry

    init() throws {
        one = try UserID("@one:x.org")
        two = try UserID("@two:y.org")
        registry = AccountRegistry(
            profiles: [
                AccountProfile(id: one, database: .shared, addedAt: Date()),
                AccountProfile(id: two, database: .own, addedAt: Date()),
            ],
            activeID: one)
    }

    private func session(_ user: UserID) throws -> StoredSession {
        StoredSession(userID: user, deviceID: try DeviceID("DEV"), payload: Data())
    }

    @Test("a push tagged for an inactive account opens that account's session")
    func tagged() throws {
        let sessions = [one: try session(one), two: try session(two)]
        let resolved = ExtensionAccount.resolve(tag: AccountHash.of(two), registry: registry, read: { $0.flatMap { sessions[$0] } })
        #expect(resolved?.session.userID == two)
        #expect(resolved?.profile?.database == .own)
    }

    @Test("an untagged push (a pusher from an older build) goes to the active account")
    func untagged() throws {
        let sessions = [one: try session(one), two: try session(two)]
        #expect(ExtensionAccount.resolve(tag: nil, registry: registry, read: { $0.flatMap { sessions[$0] } })?.session.userID == one)
    }

    @Test("a push for an account whose session is gone is never shown as another account's")
    func goneAccount() throws {
        let sessions = [one: try session(one)]
        #expect(ExtensionAccount.resolve(tag: AccountHash.of(two), registry: registry, read: { $0.flatMap { sessions[$0] } }) == nil)
    }

    @Test("before the app recorded any account, the legacy session item is used")
    func legacyOnly() throws {
        let legacy = try session(one)
        let resolved = ExtensionAccount.resolve(tag: nil, registry: AccountRegistry(), read: { $0 == nil ? legacy : nil })
        #expect(resolved?.session.userID == one)
        #expect(resolved?.profile == nil)
        #expect(ExtensionAccount.databaseDirectory(for: nil) == ExtensionAccount.databaseDirectory(for: registry.profile(one)))
        #expect(ExtensionAccount.databaseDirectory(for: registry.profile(two)).lastPathComponent == AccountHash.of(two))
    }
}
