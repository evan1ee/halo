import HaloDesignSystem
import HaloPlatform

/// The Gallery tab's photo library, read through HaloPlatform.
extension PhotoLibraryBrowser {
    static let system = PhotoLibraryBrowser(
        access: { map(SystemPhotoBrowsing.access()) },
        requestAccess: { map(await SystemPhotoBrowsing.requestAccess()) },
        recent: { limit, includeVideos in
            SystemPhotoBrowsing.recent(limit: limit, includeVideos: includeVideos)
                .map { PhotoLibraryItem(id: $0.id, isVideo: $0.isVideo, duration: $0.duration) }
        },
        thumbnail: { id, pixels in await SystemPhotoBrowsing.thumbnail(id: id, pixels: pixels) },
        load: { id in
            switch await SystemPhotoBrowsing.load(id: id) {
            case .photo(let data, let filename)?: .photo(data: data, filename: filename)
            case .video(let url, let filename, let mime)?: .video(fileURL: url, filename: filename, mimeType: mime)
            case nil: nil
            }
        },
        changes: { SystemPhotoBrowsing.changes() },
        manageLimitedSelection: { SystemPhotoBrowsing.manageLimitedSelection() }
    )

    private static func map(_ access: SystemPhotoBrowsing.Access) -> PhotoLibraryAccess {
        switch access {
        case .notDetermined: .notDetermined
        case .full: .full
        case .limited: .limited
        case .denied: .denied
        }
    }
}
