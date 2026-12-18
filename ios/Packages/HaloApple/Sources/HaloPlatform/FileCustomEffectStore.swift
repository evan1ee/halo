import Foundation
import HaloDomain
import HaloFoundation

/// `CustomEffectPort` as one JSON file in Application Support: the person's own Halo Emoji, device-wide like their effect
/// favourites. A file rather than `UserDefaults` because each recipe can be up to 32 KB. Written atomically, so a crash
/// leaves the previous library, never half of one; included in device backups so creations survive a restore.
public struct FileCustomEffectStore: CustomEffectPort, Sendable {
    let url: URL

    public init(url: URL = Self.standardURL()) { self.url = url }

    public static func standardURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return base.appendingPathComponent("HaloEmoji", isDirectory: true).appendingPathComponent("custom-effects.json")
    }

    public func load() throws(HaloError) -> CustomEffectLibrary {
        guard FileManager.default.fileExists(atPath: url.path) else { return CustomEffectLibrary() }
        guard let data = try? Data(contentsOf: url) else { throw .storage(.unavailable) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let library = try? decoder.decode(CustomEffectLibrary.self, from: data) else { throw .storage(.corrupted) }
        // A newer build's library: read nothing rather than drop fields it relies on by saving over it.
        guard library.format <= CustomEffectLibrary.currentFormat else { throw .storage(.migrationFailed) }
        return library
    }

    public func save(_ library: CustomEffectLibrary) throws(HaloError) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(library).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            throw .storage(.unavailable)
        }
    }
}
