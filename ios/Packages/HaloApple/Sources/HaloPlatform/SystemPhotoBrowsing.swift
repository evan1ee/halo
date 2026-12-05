import Foundation
#if canImport(Photos) && canImport(UIKit) && !os(macOS)
import Photos
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// Reads the photo library for the Gallery tab's own grid (founder 2026-12-03: the camera as the grid's first square, five
/// per row, which the system picker can't draw). Read access is asked when the Gallery first opens; with limited access only
/// the photos the person picked are listed. The app maps this onto the design system's `PhotoLibraryBrowser` (audit F-07).
public enum SystemPhotoBrowsing {
    public enum Access: Sendable { case notDetermined, full, limited, denied }

    public struct Item: Sendable {
        public let id: String
        public let isVideo: Bool
        public let duration: TimeInterval
    }

    public enum Pick: Sendable {
        case photo(data: Data, filename: String)
        case video(fileURL: URL, filename: String, mimeType: String)
    }

    public static func access() -> Access { map(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }

    public static func requestAccess() async -> Access { map(await PHPhotoLibrary.requestAuthorization(for: .readWrite)) }

    public static func recent(limit: Int, includeVideos: Bool) -> [Item] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = limit
        if !includeVideos { options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue) } else {
            options.predicate = NSPredicate(format: "mediaType == %d || mediaType == %d", PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        }
        let result = PHAsset.fetchAssets(with: options)
        var items: [Item] = []
        items.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            items.append(Item(id: asset.localIdentifier, isVideo: asset.mediaType == .video, duration: asset.duration))
        }
        return items
    }

    /// A square, decoded thumbnail; iCloud originals are fetched at thumbnail size when needed.
    public static func thumbnail(id: String, pixels: Int) async -> UIImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        let size = CGSize(width: pixels, height: pixels)
        return await withCheckedContinuation { continuation in
            let resumed = ResumeOnce()
            PHImageManager.default().requestImage(for: asset, targetSize: size, contentMode: .aspectFill, options: options) { image, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                // Opportunistic delivery may call twice: a quick degraded image, then the final one. The final one is waited for.
                if degraded, image != nil { return }
                if resumed.claim() { continuation.resume(returning: image) }
            }
        }
    }

    /// The original photo (its data) or video (a copy in a temporary folder of its own, which the caller removes).
    public static func load(id: String) async -> Pick? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let resources = PHAssetResource.assetResources(for: asset)
        let wanted: PHAssetResourceType = asset.mediaType == .video ? .video : .photo
        guard let resource = resources.first(where: { $0.type == wanted }) ?? resources.first else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("halo-library-\(UUID().uuidString)", isDirectory: true)
        let file = folder.appendingPathComponent(resource.originalFilename)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let options = PHAssetResourceRequestOptions()
            options.isNetworkAccessAllowed = true
            try await PHAssetResourceManager.default().writeData(for: resource, toFile: file, options: options)
        } catch {
            try? FileManager.default.removeItem(at: folder)  // best-effort: temporary copy
            return nil
        }
        if asset.mediaType == .video {
            let mime = UTType(resource.uniformTypeIdentifier)?.preferredMIMEType ?? "video/mp4"
            return .video(fileURL: file, filename: resource.originalFilename, mimeType: mime)
        }
        defer { try? FileManager.default.removeItem(at: folder) }  // best-effort: temporary copy
        guard let data = try? Data(contentsOf: file) else { return nil }
        return .photo(data: data, filename: resource.originalFilename)
    }

    /// Yields when the library or the limited selection changes.
    public static func changes() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let observer = ChangeObserver { continuation.yield() }
            PHPhotoLibrary.shared().register(observer)
            continuation.onTermination = { _ in PHPhotoLibrary.shared().unregisterChangeObserver(observer) }
        }
    }

    /// The system sheet that changes which photos a limited access covers.
    @MainActor
    public static func manageLimitedSelection() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top = scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: top)
    }

    private static func map(_ status: PHAuthorizationStatus) -> Access {
        switch status {
        case .authorized: .full
        case .limited: .limited
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    private final class ChangeObserver: NSObject, PHPhotoLibraryChangeObserver, Sendable {
        private let onChange: @Sendable () -> Void
        init(_ onChange: @escaping @Sendable () -> Void) { self.onChange = onChange }
        func photoLibraryDidChange(_ changeInstance: PHChange) { onChange() }
    }

    /// `@unchecked Sendable` justification: `done` is only read and written under `lock`.
    private final class ResumeOnce: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        func claim() -> Bool { lock.withLock { defer { done = true }; return !done } }
    }
}
#endif
