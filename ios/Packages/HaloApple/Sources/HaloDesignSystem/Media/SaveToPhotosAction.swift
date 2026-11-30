import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif

/// What a viewer asks the system photo library to keep (audit F-07).
public enum PhotoLibraryMediaKind: Sendable, Equatable {
    case photo
    case video
}

/// How a save to the photo library ended.
public enum PhotoLibrarySaveOutcome: Sendable, Equatable {
    case saved
    /// The person hasn't allowed Halo to add to their photos.
    case notAllowed
    case failed
}

/// Saves a file on disk to the system photo library. The design system only calls it; the Photos code lives in
/// `HaloPlatform` (`SystemPhotoLibrary`), and the app puts it in the environment (audit F-07, AGENTS §5).
public struct SaveToPhotosAction: Sendable {
    private let save: @Sendable (URL, PhotoLibraryMediaKind) async -> PhotoLibrarySaveOutcome

    public init(_ save: @escaping @Sendable (URL, PhotoLibraryMediaKind) async -> PhotoLibrarySaveOutcome) {
        self.save = save
    }

    public func callAsFunction(_ fileURL: URL, kind: PhotoLibraryMediaKind) async -> PhotoLibrarySaveOutcome {
        await save(fileURL, kind)
    }

    /// The environment's default, when no photo library was given (previews, tests): every save fails.
    public static let unavailable = SaveToPhotosAction { _, _ in .failed }

    /// The toast a viewer shows after a save.
    public static func message(for outcome: PhotoLibrarySaveOutcome, kind: PhotoLibraryMediaKind) -> String {
        switch (outcome, kind) {
        case (.saved, _): String(localized: "Saved to Photos", bundle: .module)
        case (.notAllowed, _): String(localized: "Allow Photos access in Settings", bundle: .module)
        case (.failed, .photo): String(localized: "Couldn't save photo", bundle: .module)
        case (.failed, .video): String(localized: "Couldn't save video", bundle: .module)
        }
    }
}

#if canImport(SwiftUI)
private struct SaveToPhotosKey: EnvironmentKey {
    static let defaultValue = SaveToPhotosAction.unavailable
}

public extension EnvironmentValues {
    /// Saves a photo or video file to the system photo library (set by the app from `HaloPlatform.SystemPhotoLibrary`).
    var saveToPhotos: SaveToPhotosAction {
        get { self[SaveToPhotosKey.self] }
        set { self[SaveToPhotosKey.self] = newValue }
    }
}
#endif
