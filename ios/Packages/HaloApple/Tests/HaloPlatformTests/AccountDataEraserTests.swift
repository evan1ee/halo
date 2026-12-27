import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloPlatform

@Suite("AccountDataEraser")
struct AccountDataEraserTests {
    private func make() throws -> (AccountDataLocations, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("halo-eraser-\(UUID().uuidString)", isDirectory: true)
        let locations = AccountDataLocations(
            stores: root.appendingPathComponent("matrix", isDirectory: true),
            shareInbox: root.appendingPathComponent("share-inbox", isDirectory: true),
            search: root.appendingPathComponent("search", isDirectory: true),
            chatShortcuts: root.appendingPathComponent("chat-shortcuts.json"))
        return (locations, root)
    }

    private func fill(_ locations: AccountDataLocations) throws {
        let fm = FileManager.default
        for directory in [locations.stores.appendingPathComponent("halo"), locations.stores.appendingPathComponent("store-1"), locations.shareInbox, locations.search.appendingPathComponent("abc")] {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: directory.appendingPathComponent("file"))
        }
        try Data("[]".utf8).write(to: locations.chatShortcuts)
    }

    @Test("sign-out leaves nothing: stores, share inbox, search index, shortcuts, the database key and the KLIPY shelf are gone (AC-AUTH-4)")
    func erases() async throws {
        let (locations, root) = try make()
        defer { try? FileManager.default.removeItem(at: root) }
        try fill(locations)
        let keychain = InMemoryKeychain()
        let user = try UserID("@alice:example.org")
        try await keychain.write(Data(repeating: 1, count: 32), for: .haloDatabaseKey(user))
        let suite = "halo-eraser-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        await KlipyShelfStore(account: user, defaults: defaults).save(KlipyShelf())
        #expect(defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("halo.klipy.shelf.") })
        #expect(AccountDataEraser.leftovers(in: locations).count == 4)

        await AccountDataEraser.erase(locations, account: user, keychain: keychain, defaults: defaults)

        #expect(AccountDataEraser.leftovers(in: locations).isEmpty)
        #expect(try await keychain.read(.haloDatabaseKey(user)) == nil)
        #expect(!defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("halo.klipy.shelf.") })
        // Nothing else in the container either.
        let rest = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        #expect(rest.isEmpty, "\(rest)")
    }

    @Test("a Spotlight index that doesn't answer holds nothing up: the files and the key are gone and the erase returns", .timeLimit(.minutes(1)))
    func slowSystemIndex() async throws {
        let (locations, root) = try make()
        defer { try? FileManager.default.removeItem(at: root) }
        try fill(locations)
        let keychain = InMemoryKeychain()
        let user = try UserID("@alice:example.org")
        try await keychain.write(Data(repeating: 1, count: 32), for: .haloDatabaseKey(user))
        let shortcuts = SilentShortcuts()

        let systemIndex = await AccountDataEraser.erase(locations, account: user, keychain: keychain, shortcuts: shortcuts)

        #expect(AccountDataEraser.leftovers(in: locations).isEmpty)
        #expect(try await keychain.read(.haloDatabaseKey(user)) == nil)
        #expect(!shortcuts.isCleared.withLock { $0 }, "it still waits for its answer")
        shortcuts.answer.finish()
        await systemIndex?.value
        #expect(shortcuts.isCleared.withLock { $0 }, "the chats still leave Spotlight")
    }

    @Test("with no account known (restored backup, killed sign-out) the files still go, and erasing twice is harmless")
    func erasesLeftovers() async throws {
        let (locations, root) = try make()
        defer { try? FileManager.default.removeItem(at: root) }
        try fill(locations)
        await AccountDataEraser.erase(locations, account: nil, keychain: InMemoryKeychain())
        await AccountDataEraser.erase(locations, account: nil, keychain: InMemoryKeychain())
        #expect(AccountDataEraser.leftovers(in: locations).isEmpty)
    }

    @Test("stores, staged shares, search index and shortcuts are excluded from backups, and the flag reaches new files (AC-SEC-4)")
    func excludedFromBackup() throws {
        let (locations, root) = try make()
        defer { try? FileManager.default.removeItem(at: root) }
        try fill(locations)
        AccountDataEraser.excludeFromBackup(locations)
        for url in locations.all {
            #expect(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true, "\(url.lastPathComponent)")
        }
        // The folders are made and flagged before anything is written to them.
        let (fresh, freshRoot) = try make()
        defer { try? FileManager.default.removeItem(at: freshRoot) }
        AccountDataEraser.prepareStoreFolders(fresh)
        #expect(try fresh.stores.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(try fresh.shareInbox.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(!FileManager.default.fileExists(atPath: fresh.search.path))
    }

    @Test("removing account B while A stays leaves A's store, database folder, search index, database key and the shared database (AC-MA-1)")
    func erasesOneAccount() async throws {
        let (locations, root) = try make()
        defer { try? FileManager.default.removeItem(at: root) }
        let fm = FileManager.default
        let alice = try UserID("@alice:example.org"), bob = try UserID("@bob:example.org")
        let (a, b) = (AccountHash.of(alice), AccountHash.of(bob))
        func put(_ url: URL) throws {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url.appendingPathComponent("file"))
        }
        let halo = locations.stores.appendingPathComponent("halo")
        for url in [locations.stores.appendingPathComponent("store-a"), locations.stores.appendingPathComponent("store-b"),
                    locations.stores.appendingPathComponent("store-orphan"), halo.appendingPathComponent(a), halo.appendingPathComponent(b),
                    locations.search.appendingPathComponent(a), locations.search.appendingPathComponent(b), locations.shareInbox] {
            try put(url)
        }
        try Data("db".utf8).write(to: halo.appendingPathComponent("halo.sqlite"))
        try Data("[]".utf8).write(to: locations.chatShortcuts)
        let keychain = InMemoryKeychain()
        try await keychain.write(Data(repeating: 1, count: 32), for: .haloDatabaseKey(alice))
        try await keychain.write(Data(repeating: 2, count: 32), for: .haloDatabaseKey(bob))

        await AccountDataEraser.erase(locations, account: bob, keeping: [KeptAccount(userID: alice, storeID: "store-a")], keychain: keychain)

        func exists(_ url: URL) -> Bool { fm.fileExists(atPath: url.path) }
        #expect(exists(locations.stores.appendingPathComponent("store-a")))
        #expect(exists(halo.appendingPathComponent(a)))
        #expect(exists(halo.appendingPathComponent("halo.sqlite")))
        #expect(exists(locations.search.appendingPathComponent(a)))
        #expect(exists(locations.shareInbox))
        #expect(try await keychain.read(.haloDatabaseKey(alice)) != nil)
        #expect(!exists(locations.stores.appendingPathComponent("store-b")))
        #expect(!exists(locations.stores.appendingPathComponent("store-orphan")))
        #expect(!exists(halo.appendingPathComponent(b)))
        #expect(!exists(locations.search.appendingPathComponent(b)))
        #expect(!exists(locations.chatShortcuts))
        #expect(try await keychain.read(.haloDatabaseKey(bob)) == nil)
    }

    @Test("an orphan clean-up with a kept account whose session can't be read right now still keeps that account (A7)")
    func orphanCleanupKeepsUnreadableAccount() async throws {
        let (locations, root) = try make()
        defer { try? FileManager.default.removeItem(at: root) }
        let alice = try UserID("@alice:example.org")
        let store = locations.stores.appendingPathComponent("store-a")
        let index = locations.search.appendingPathComponent(AccountHash.of(alice))
        for url in [store, index] { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        let keychain = InMemoryKeychain()
        try await keychain.write(Data(repeating: 1, count: 32), for: .haloDatabaseKey(alice))
        await AccountDataEraser.erase(locations, account: nil, keeping: [KeptAccount(userID: alice, storeID: "store-a")], keychain: keychain)
        #expect(FileManager.default.fileExists(atPath: store.path))
        #expect(FileManager.default.fileExists(atPath: index.path))
        #expect(try await keychain.read(.haloDatabaseKey(alice)) != nil)
    }
}

/// A system index whose answer comes only when `answer` finishes.
private final class SilentShortcuts: ChatShortcutPort {
    let answer: AsyncStream<Void>.Continuation
    let isCleared = Mutex(false)
    private let answered: AsyncStream<Void>

    init() { (answered, answer) = AsyncStream.makeStream() }

    func load() -> [ChatShortcut] { [] }
    func replace(with shortcuts: [ChatShortcut]) async {}
    func startClearing() -> Task<Void, Never> {
        Task {
            for await _ in answered {}
            isCleared.withLock { $0 = true }
        }
    }
}
