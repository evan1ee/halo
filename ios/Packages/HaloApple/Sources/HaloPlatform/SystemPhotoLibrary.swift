import Foundation
#if canImport(Photos)
import Photos
#endif

/// Adds photo and video files to the system photo library (add-only access), for the media viewers' Save button
/// (audit F-07: Photos code lives in `HaloPlatform`, not in the design system).
public enum SystemPhotoLibrary {
    public enum Kind: Sendable { case photo, video }

    public enum Outcome: Sendable, Equatable {
        case saved
        case notAllowed
        case failed
    }

    /// Asks for add-only access when needed, then saves the file at `fileURL` as a new asset.
    public static func save(fileURL: URL, kind: Kind) async -> Outcome {
        #if canImport(Photos) && !os(macOS)
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return .notAllowed }
        let resource: PHAssetResourceType = kind == .photo ? .photo : .video
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: resource, fileURL: fileURL, options: nil)
            }
            return .saved
        } catch {
            return .failed
        }
        #else
        return .failed
        #endif
    }
}
