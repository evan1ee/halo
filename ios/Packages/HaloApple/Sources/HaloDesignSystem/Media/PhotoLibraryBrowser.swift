import Foundation
#if canImport(UIKit)
import SwiftUI
import UIKit

/// How much of the photo library Halo may read (the Gallery tab's grid).
public enum PhotoLibraryAccess: Sendable, Equatable {
    /// Not asked yet: the Gallery asks when it opens.
    case notDetermined
    case full
    /// Only the photos the person picked; they can change the pick from the grid.
    case limited
    /// Declined or restricted: the Gallery offers the system picker, which needs no access.
    case denied
    /// No photo library here (previews, tests).
    case unavailable

    public var canBrowse: Bool { self == .full || self == .limited }
}

/// One photo or video in the library, newest first.
public struct PhotoLibraryItem: Sendable, Hashable, Identifiable {
    public let id: String
    public let isVideo: Bool
    /// Seconds, for a video.
    public let duration: TimeInterval

    public init(id: String, isVideo: Bool, duration: TimeInterval = 0) {
        self.id = id
        self.isVideo = isVideo
        self.duration = duration
    }
}

/// A library item's original, ready to attach.
public enum PhotoLibraryPick: Sendable {
    case photo(data: Data, filename: String)
    /// A copy in a temporary folder of its own: the caller removes the folder.
    case video(fileURL: URL, filename: String, mimeType: String)
}

/// Reads the photo library for the Gallery tab's own grid (founder: the camera as the grid's first square, five per row).
/// The design system and features only call it; the Photos code lives in `HaloPlatform` (`SystemPhotoLibrary`), and the app
/// puts it in the environment (audit F-07, AGENTS §5).
public struct PhotoLibraryBrowser: Sendable {
    public var access: @Sendable () -> PhotoLibraryAccess
    public var requestAccess: @Sendable () async -> PhotoLibraryAccess
    /// The newest `limit` photos (and videos when asked), newest first.
    public var recent: @Sendable (_ limit: Int, _ includeVideos: Bool) async -> [PhotoLibraryItem]
    /// A square thumbnail at about `pixels` on its side, already decoded.
    public var thumbnail: @Sendable (_ id: String, _ pixels: Int) async -> UIImage?
    public var load: @Sendable (_ id: String) async -> PhotoLibraryPick?
    /// Yields whenever the library (or the limited selection) changes.
    public var changes: @Sendable () -> AsyncStream<Void>
    /// Shows the system sheet to change which photos a limited access covers.
    public var manageLimitedSelection: @MainActor () -> Void

    public init(
        access: @escaping @Sendable () -> PhotoLibraryAccess,
        requestAccess: @escaping @Sendable () async -> PhotoLibraryAccess,
        recent: @escaping @Sendable (_ limit: Int, _ includeVideos: Bool) async -> [PhotoLibraryItem],
        thumbnail: @escaping @Sendable (_ id: String, _ pixels: Int) async -> UIImage?,
        load: @escaping @Sendable (_ id: String) async -> PhotoLibraryPick?,
        changes: @escaping @Sendable () -> AsyncStream<Void>,
        manageLimitedSelection: @escaping @MainActor () -> Void
    ) {
        self.access = access
        self.requestAccess = requestAccess
        self.recent = recent
        self.thumbnail = thumbnail
        self.load = load
        self.changes = changes
        self.manageLimitedSelection = manageLimitedSelection
    }

    /// The environment's default, when no photo library was given (previews, tests).
    public static let unavailable = PhotoLibraryBrowser(
        access: { .unavailable }, requestAccess: { .unavailable }, recent: { _, _ in [] }, thumbnail: { _, _ in nil },
        load: { _ in nil }, changes: { AsyncStream { $0.finish() } }, manageLimitedSelection: {})
}

private struct PhotoLibraryBrowserKey: EnvironmentKey {
    static let defaultValue = PhotoLibraryBrowser.unavailable
}

public extension EnvironmentValues {
    /// The photo library for the Gallery tab (set by the app from `HaloPlatform.SystemPhotoLibrary`).
    var photoLibrary: PhotoLibraryBrowser {
        get { self[PhotoLibraryBrowserKey.self] }
        set { self[PhotoLibraryBrowserKey.self] = newValue }
    }
}
#endif
