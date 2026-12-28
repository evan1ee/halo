import Foundation
import HaloDomain
import HaloFoundation

/// `RoomBackgroundPort` as an index file, a message colour file and one file per picture, in the account's own folder (`halo/<hash>/`): removing the
/// account deletes that folder, and like all of Halo's stores it stays out of backups.
public struct FileRoomBackgroundStore: RoomBackgroundPort, Sendable {
    private struct Index: Codable {
        var format = 1
        var rooms: [String: RoomBackground]
    }

    let directory: URL
    private let images: ImagePreparer
    private var indexURL: URL { directory.appendingPathComponent("index.json") }

    private var colorsURL: URL { directory.appendingPathComponent("colors.json") }

    /// A screen's worth of pixels: the picture is only ever shown behind a chat.
    public init(directory: URL, images: ImagePreparer = ImagePreparer(maximumDimension: 2048, jpegQuality: 0.8)) {
        self.directory = directory
        self.images = images
    }

    public static func directory(for account: UserID, stores: URL = HaloShared.storeDirectory()) -> URL {
        stores.appendingPathComponent(AccountDataEraser.haloFolder, isDirectory: true)
            .appendingPathComponent(AccountHash.of(account), isDirectory: true)
            .appendingPathComponent("backgrounds", isDirectory: true)
    }

    public func load() throws(HaloError) -> [String: RoomBackground] {
        var rooms: [String: RoomBackground] = [:]
        if FileManager.default.fileExists(atPath: indexURL.path) {
            guard let data = try? Data(contentsOf: indexURL) else { throw .storage(.unavailable) }
            // A damaged index starts over: there is nothing in it the person can't pick again.
            rooms = (try? JSONDecoder().decode(Index.self, from: data))?.rooms ?? [:]
        }
        removeUnusedPhotos(rooms)
        return rooms
    }

    public func save(_ backgrounds: [String: RoomBackground]) throws(HaloError) {
        do {
            try write(JSONEncoder().encode(Index(rooms: backgrounds)), to: indexURL)
        } catch {
            throw .storage(.unavailable)
        }
    }

    public func loadMessageColors() throws(HaloError) -> [String: String] {
        guard FileManager.default.fileExists(atPath: colorsURL.path) else { return [:] }
        guard let data = try? Data(contentsOf: colorsURL) else { throw .storage(.unavailable) }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    public func saveMessageColors(_ colors: [String: String]) throws(HaloError) {
        do {
            try write(JSONEncoder().encode(colors), to: colorsURL)
        } catch {
            throw .storage(.unavailable)
        }
    }

    @concurrent public func addPhoto(_ data: Data) async throws(HaloError) -> String {
        let image = try images.prepare(data: data, filename: "background")
        let name = UUID().uuidString
        do {
            try write(image.data, to: photoURL(name))
        } catch {
            throw .storage(.unavailable)
        }
        return name
    }

    public func removePhoto(_ name: String) { try? FileManager.default.removeItem(at: photoURL(name)) }

    public func photoURL(_ name: String) -> URL {
        // The last component only: a name read from the index never leads out of the folder.
        directory.appendingPathComponent((name as NSString).lastPathComponent)
    }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Pictures left by a crash between writing one and naming it in the index.
    private func removeUnusedPhotos(_ rooms: [String: RoomBackground]) {
        var used: Set<String> = [indexURL.lastPathComponent, colorsURL.lastPathComponent]
        for case .photo(let name, _) in rooms.values { used.insert(photoURL(name).lastPathComponent) }
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where !used.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
    }
}
