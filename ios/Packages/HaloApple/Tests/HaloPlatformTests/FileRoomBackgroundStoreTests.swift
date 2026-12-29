import CoreGraphics
import Foundation
import HaloDomain
import HaloFoundation
@testable import HaloPlatform
import HaloTestSupport
import ImageIO
import Testing
import UniformTypeIdentifiers

@Suite("FileRoomBackgroundStore")
struct FileRoomBackgroundStoreTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("backgrounds-\(UUID().uuidString)", isDirectory: true)
    private var store: FileRoomBackgroundStore { FileRoomBackgroundStore(directory: root.appendingPathComponent("backgrounds")) }

    /// A JPEG that says where it was taken.
    private func geotaggedPhoto(width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 52.1, kCGImagePropertyGPSLatitudeRef: "N"]
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyGPSDictionary: gps] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func properties(_ source: CGImageSource?) throws -> [CFString: Any] {
        let source = try #require(source)
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test("a photo is kept shrunk and without its location, and the choices round-trip")
    func roundTrip() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let original = try geotaggedPhoto(width: 3000, height: 1500)
        #expect(try properties(CGImageSourceCreateWithData(original as CFData, nil))[kCGImagePropertyGPSDictionary] != nil)

        let name = try await store.addPhoto(original)
        let choices: [String: RoomBackground] = ["!a:example.org": .photo(name), "!b:example.org": .scene("dawn")]
        try store.save(choices)
        #expect(try store.load() == choices)

        let kept = try properties(CGImageSourceCreateWithURL(store.photoURL(name) as CFURL, nil))
        #expect(kept[kCGImagePropertyPixelWidth] as? Int == 2048)
        #expect(kept[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test("loading removes pictures no room or default uses; a damaged index starts over")
    func prunes() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let used = try await store.addPhoto(geotaggedPhoto(width: 20, height: 20))
        let defaultUsed = try await store.addPhoto(geotaggedPhoto(width: 20, height: 20))
        let orphan = try await store.addPhoto(geotaggedPhoto(width: 20, height: 20))
        let tuned = PhotoBackgroundAdjustments(blur: 6, dim: 0.25, autoDimInDarkMode: false)
        let graphicStyle = GraphicBackgroundStyle(palette: "sakura", intensity: .vivid, darkStyle: .tintedCanvas)
        let choices: [String: RoomBackground] = [
            "!a:example.org": .photo(used),
            "!b:example.org": .plain,
            "!c:example.org": .scene("aurora", showsPattern: false),
            "!d:example.org": .graphic("cosmos", style: graphicStyle),
            RoomBackground.defaultKey: .photo(defaultUsed, adjustments: tuned),
        ]
        try store.save(choices)
        #expect(try store.load() == choices)
        #expect(FileManager.default.fileExists(atPath: store.photoURL(used).path))
        #expect(FileManager.default.fileExists(atPath: store.photoURL(defaultUsed).path))
        #expect(!FileManager.default.fileExists(atPath: store.photoURL(orphan).path))

        try Data("{".utf8).write(to: store.directory.appendingPathComponent("index.json"))
        #expect(try store.load().isEmpty)
    }

    @Test("message colours round-trip and survive the pruning of unused files; a damaged file starts over")
    func messageColors() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(try store.loadMessageColors().isEmpty)
        try store.saveMessageColors(["!a:example.org": "ocean"])
        _ = try store.load()
        #expect(try store.loadMessageColors() == ["!a:example.org": "ocean"])
        try Data("{".utf8).write(to: store.directory.appendingPathComponent("colors.json"))
        #expect(try store.loadMessageColors().isEmpty)
    }

    @Test("bytes that aren't a picture are refused, and a stored name can't lead out of the folder")
    func refuses() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        await #expect(throws: HaloError.invalidInput("NOT_AN_IMAGE")) { try await store.addPhoto(Data("text".utf8)) }
        #expect(store.photoURL("../../halo.sqlite").deletingLastPathComponent().path == store.directory.path)
    }

    @Test("removing an account deletes its backgrounds and leaves another account's")
    func erasedWithTheAccount() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let locations = AccountDataLocations(
            stores: root.appendingPathComponent("stores"), shareInbox: root.appendingPathComponent("inbox"),
            search: root.appendingPathComponent("search"), chatShortcuts: root.appendingPathComponent("chats.json"))
        let alice = try UserID("@alice:example.org"), bob = try UserID("@bob:example.org")
        for user in [alice, bob] {
            let directory = FileRoomBackgroundStore.directory(for: user, stores: locations.stores)
            try FileRoomBackgroundStore(directory: directory).save(["!a:example.org": .scene("dawn")])
        }
        await AccountDataEraser.erase(
            locations, account: bob, keeping: [KeptAccount(userID: alice, storeID: "a")], keychain: InMemoryKeychain())
        let kept = FileRoomBackgroundStore(directory: FileRoomBackgroundStore.directory(for: alice, stores: locations.stores))
        let gone = FileRoomBackgroundStore(directory: FileRoomBackgroundStore.directory(for: bob, stores: locations.stores))
        #expect(try kept.load().count == 1)
        #expect(!FileManager.default.fileExists(atPath: gone.directory.path))
    }
}
