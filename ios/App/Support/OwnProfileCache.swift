import Foundation
import HaloFoundation
import HaloPlatform

/// An account's last known name and photo, so the avatar button and the account switcher draw on the first frame.
/// One file per account in its own folder (`halo/<hash>/`), which removing the account deletes.
struct OwnProfileCache: Codable {
    var user: String?
    var name: String?
    var avatar: Data?
    /// Whether the server keeps a status, as last read; `nil` if it never was.
    var offersStatus: Bool?
    var status: String?
    var statusEnd: Date?

    private static func url(user: String) -> URL? {
        guard let account = try? UserID(user) else { return nil }
        return HaloShared.storeDirectory().appendingPathComponent("halo", isDirectory: true)
            .appendingPathComponent(AccountHash.of(account), isDirectory: true).appendingPathComponent("own-profile.json")
    }

    static func load(user: String?) -> OwnProfileCache? {
        guard let user, let url = url(user: user), let data = try? Data(contentsOf: url),
              let cached = try? JSONDecoder().decode(OwnProfileCache.self, from: data), cached.user == user else { return nil }
        return cached
    }

    /// The photo and the status are fetched at once, and each writes the file.
    private static let writing = NSLock()

    /// Changes what is kept of `user` and leaves the rest.
    static func update(user: String?, _ change: (inout OwnProfileCache) -> Void) {
        guard let user else { return }
        writing.withLock {
            var cache = load(user: user) ?? OwnProfileCache(user: user)
            change(&cache)
            save(cache)
        }
    }

    static func save(_ cache: OwnProfileCache) {
        guard let user = cache.user, let url = url(user: user), let data = try? JSONEncoder().encode(cache) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
