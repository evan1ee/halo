import CryptoKit
import Foundation
import HaloDomain
import HaloFoundation
import ImageIO
import UniformTypeIdentifiers

/// `NotificationAvatarPort` over a folder per account in the App Group. The app writes, the notification extension reads.
///
/// A file is named by a digest of the photo's address on the server, not of the person: the name tells nobody who it is, and
/// a changed photo has a new name, so an old photo is never shown for a new one.
public struct NotificationAvatarStore: NotificationAvatarPort {
    static let maximumPixels = 96
    static let maximumBytes = 32 * 1024
    static let maximumCount = 100

    private let root: URL
    private let directory: URL
    private let isLocked: @Sendable () -> Bool

    /// - Parameters:
    ///   - account: the `AccountHash` of the account.
    ///   - isLocked: whether App Lock is on.
    public init(root: URL, account: String, isLocked: @escaping @Sendable () -> Bool) {
        self.root = root
        directory = root.appendingPathComponent(account, isDirectory: true)
        self.isLocked = isLocked
    }

    /// Every account's folder: inside the App Group container, else Application Support (unsigned simulator builds).
    public static func defaultRoot(bundle: Bundle = .main) -> URL {
        HaloShared.shareInboxDirectory(bundle: bundle).deletingLastPathComponent().appendingPathComponent("notification-avatars", isDirectory: true)
    }

    /// Deletes every account's photos (App Lock was turned on).
    public static func removeAll(in root: URL) { try? FileManager.default.removeItem(at: root) }

    // MARK: Reading (extension)

    /// The stored photo; `nil` when there is none, App Lock is on, or the file isn't the small picture `save` writes. Only the
    /// header is read, so a damaged or oversized file costs the extension no memory.
    public func photo(for avatar: MediaRef) -> Data? {
        let file = file(for: avatar)
        guard !isLocked(), let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= Self.maximumBytes,
              let data = try? Data(contentsOf: file),
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              (1...Self.maximumPixels).contains(width), (1...Self.maximumPixels).contains(height)
        else { return nil }
        return data
    }

    // MARK: Writing (app)

    public var capacity: Int { Self.maximumCount }

    @concurrent public func has(_ avatar: MediaRef) async -> Bool {
        let file = file(for: avatar)
        guard FileManager.default.fileExists(atPath: file.path) else { return false }
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        return true
    }

    @concurrent public func prepare(_ data: Data) async -> Data? { Self.shrink(data) }

    public func save(_ prepared: Data, for avatar: MediaRef) -> Bool {
        guard !isLocked(), prepared.count <= Self.maximumBytes else { return false }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            var flagged = root
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try flagged.setResourceValues(values)
            // Readable while the phone is locked: that is when most notifications arrive.
            try prepared.write(to: file(for: avatar), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { return false }
        // App Lock may have been turned on, and the folder emptied, between the check and the write.
        guard isLocked() else { return true }
        Self.removeAll(in: root)
        return false
    }

    /// Drops the photos unused for longest beyond the limit. It only deletes, so it may run beside a sign-out.
    @concurrent public func trim() async {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        guard files.count > Self.maximumCount else { return }
        let dated = files.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
        for (url, _) in dated.sorted(by: { $0.1 < $1.1 }).prefix(files.count - Self.maximumCount) { try? fm.removeItem(at: url) }
    }

    func file(for avatar: MediaRef) -> URL {
        let digest = SHA256.hash(data: Data(avatar.token.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest)
    }

    /// The first frame, at most `maximumPixels` wide and high, as a JPEG without the original's metadata.
    static func shrink(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixels,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        // JPEG has no transparency; without a background see-through parts would turn black.
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(bounds)
        context.draw(image, in: bounds)
        let output = NSMutableData()
        guard let flat = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, flat, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length <= maximumBytes else { return nil }
        return output as Data
    }
}
