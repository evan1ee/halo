import CoreGraphics
import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers
@testable import HaloPlatform

/// A picture of one colour.
func testPicture(width: Int = 400, height: Int = 200, type: UTType = .png) throws -> Data {
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let output = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(destination))
    return output as Data
}

@Suite("NotificationAvatarStore (ADR-0048)")
struct NotificationAvatarStoreTests {
    private final class Lock: Sendable {
        let isOn = Mutex(false)
    }

    private let photo = MediaRef(token: #"{"url":"mxc://example.org/alicePhoto"}"#)

    private func makeRoot() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("halo-avatars-\(UUID().uuidString)", isDirectory: true) }

    private func store(_ root: URL, account: String = "a", lock: Lock = Lock()) -> NotificationAvatarStore {
        NotificationAvatarStore(root: root, account: account, isLocked: { lock.isOn.withLock { $0 } })
    }

    @Test("a photo is shrunk, stored for one account, kept out of backups and named without its address")
    func stores() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = store(root)
        #expect(await store.has(photo) == false)
        #expect(store.photo(for: photo) == nil)
        let small = try #require(await store.prepare(try testPicture()))
        #expect(store.save(small, for: photo))

        #expect(await store.has(photo))
        #expect(store.photo(for: photo) == small)
        #expect(small.count <= NotificationAvatarStore.maximumBytes)
        let source = try #require(CGImageSourceCreateWithData(small as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect((image.width, image.height) == (96, 48))
        #expect(self.store(root, account: "b").photo(for: photo) == nil, "another account's photo")
        #expect(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        let name = store.file(for: photo).lastPathComponent
        #expect(name.count == 64 && name.allSatisfy(\.isHexDigit))
    }

    @Test("a damaged, cut off, oversized or missing file means no photo")
    func damaged() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = store(root)
        #expect(await store.prepare(Data("not a picture".utf8)) == nil)
        let small = try #require(await store.prepare(try testPicture()))
        #expect(store.save(small, for: photo))
        for bad in [Data(), Data("x".utf8), small.prefix(small.count / 2), try testPicture(), small + Data(count: NotificationAvatarStore.maximumBytes)] {
            try bad.write(to: store.file(for: photo))
            #expect(store.photo(for: photo) == nil, "\(bad.count) bytes")
        }
    }

    @Test("the photos unused for longest go when there are too many")
    func bounded() async throws {
        let root = makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = store(root)
        let small = try #require(await store.prepare(try testPicture(width: 8, height: 8)))
        let refs = (0..<NotificationAvatarStore.maximumCount).map { MediaRef(token: "p\($0)") }
        for (index, ref) in refs.enumerated() {
            #expect(store.save(small, for: ref))
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: Double(index))], ofItemAtPath: store.file(for: ref).path)
        }
        #expect(await store.has(refs[0]), "asking for the oldest makes it a used one")
        #expect(store.save(small, for: photo))
        await store.trim()
        #expect(store.photo(for: photo) != nil)
        #expect(store.photo(for: refs[0]) != nil)
        #expect(store.photo(for: refs[1]) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("a").path).count == NotificationAvatarStore.maximumCount)
    }

    @Test("with App Lock on nothing is written or read, and turning it on deletes every account's photos")
    func appLock() async throws {
        let root = makeRoot()
        let name = "one.mbm.halo.tests.avatarlock.\(UUID().uuidString)"
        defer {
            try? FileManager.default.removeItem(at: root)
            UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
        }
        let flag = AppLockSharedFlag(suiteName: name, notificationAvatars: root)
        let stores = ["a", "b"].map { NotificationAvatarStore(root: root, account: $0, isLocked: { flag.isEnabled }) }
        let small = try #require(await stores[0].prepare(try testPicture()))
        for store in stores { #expect(store.save(small, for: photo)) }
        for store in stores { #expect(await store.has(photo)) }

        flag.setEnabled(true)
        #expect(!FileManager.default.fileExists(atPath: root.path))
        #expect(!stores[0].save(small, for: photo))
        #expect(!FileManager.default.fileExists(atPath: root.path))

        // Left behind by a Halo that was killed while turning App Lock on: unreadable, and gone at the next launch.
        try FileManager.default.createDirectory(at: root.appendingPathComponent("a"), withIntermediateDirectories: true)
        try small.write(to: stores[0].file(for: photo))
        #expect(stores[0].photo(for: photo) == nil)
        _ = AppLockSharedFlag(suiteName: name)  // an extension reads the flag and deletes nothing
        #expect(FileManager.default.fileExists(atPath: root.path))
        _ = AppLockSharedFlag(suiteName: name, notificationAvatars: root)
        #expect(!FileManager.default.fileExists(atPath: root.path))
    }

    @Test("signing out deletes that account's photos and leaves another account's; the last sign-out leaves nothing")
    func signOut() async throws {
        let base = makeRoot()
        defer { try? FileManager.default.removeItem(at: base) }
        let root = base.appendingPathComponent("notification-avatars", isDirectory: true)
        let locations = AccountDataLocations(
            stores: base.appendingPathComponent("matrix"), shareInbox: base.appendingPathComponent("share"), search: base.appendingPathComponent("search"),
            chatShortcuts: base.appendingPathComponent("chats.json"), notificationAvatars: root)
        let alice = try UserID("@alice:example.org"), bob = try UserID("@bob:example.org")
        let (a, b) = (store(root, account: AccountHash.of(alice)), store(root, account: AccountHash.of(bob)))
        let small = try #require(await a.prepare(try testPicture()))
        #expect(a.save(small, for: photo))
        #expect(b.save(small, for: photo))

        await AccountDataEraser.erase(locations, account: bob, keeping: [KeptAccount(userID: alice, storeID: "s")], keychain: InMemoryKeychain())
        #expect(await a.has(photo))
        #expect(await b.has(photo) == false)
        await AccountDataEraser.erase(locations, account: alice, keychain: InMemoryKeychain())
        #expect(!FileManager.default.fileExists(atPath: root.path))
    }
}
