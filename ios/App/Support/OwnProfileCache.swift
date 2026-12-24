import Foundation
import HaloFoundation
import HaloPlatform

/// An account's last known name and photo, so the avatar button and the account switcher draw on the first frame.
/// One file per account in its own folder (`halo/<hash>/`), which removing the account deletes.
struct OwnProfileCache: Codable {
    var user: String?
    var name: String?
    var avatar: Data?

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

    static func save(_ cache: OwnProfileCache) {
        guard let user = cache.user, let url = url(user: user), let data = try? JSONEncoder().encode(cache) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
