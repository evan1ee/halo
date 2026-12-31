import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `MediaPort` over the SDK client's media API. Decryption of encrypted media happens inside the SDK.
/// It takes the signed-in client from the session once and downloads on its own, so no download runs on the session actor.
public final class MatrixMediaPort: MediaPort, Sendable {
    private let session: MatrixSessionPort

    public init(session: MatrixSessionPort) { self.session = session }

    public func thumbnail(_ ref: MediaRef, width: Int, height: Int) async throws(HaloError) -> Data {
        try await data(ref, thumbnail: (width, height))
    }

    public func content(_ ref: MediaRef) async throws(HaloError) -> Data {
        try await data(ref, thumbnail: nil)
    }

    /// Downloads media straight to a file (decrypting it there) and moves it into `directory`: the SDK writes the bytes to
    /// its own temporary file as they arrive, so a 100 MB video is never one block in memory. `useCache: true` serves already-cached
    /// files (including own uploads and previously opened files within `MatrixStoragePort.defaultMediaRetentionPolicy.maxFileSize`)
    /// without a network request.
    public func file(_ ref: MediaRef, name: String, mimeType: String?, in directory: URL) async throws(HaloError) -> URL {
        let client = try await session.signedInClient()
        let target = directory.appendingPathComponent(Self.safeFileName(name))
        do {
            // Only Matrix `mxc://` URIs are accepted directly (e.g. inline custom emoticons); arbitrary HTTP URLs are never fetched.
            let source = ref.token.hasPrefix("mxc://")
                ? try MediaSource.fromUrl(url: ref.token)
                : try MediaSource.fromJson(json: ref.token)
            let handle = try await client.getMediaFile(
                mediaSource: source, filename: target.lastPathComponent, mimeType: mimeType ?? "application/octet-stream", useCache: true,
                tempDir: directory.path, progressWatcher: nil)
            if try handle.persist(path: target.path) { return target }
            // Not moved (the file is already where it should be, or the name is taken): use the SDK's own path.
            return URL(fileURLWithPath: try handle.path())
        } catch { throw ErrorMapper.map(error) }
    }

    /// Downloads media for a reference made by `TimelineMapper.ref`.
    private func data(_ ref: MediaRef, thumbnail: (width: Int, height: Int)?) async throws(HaloError) -> Data {
        let client = try await session.signedInClient()
        do {
            // Only Matrix `mxc://` URIs are accepted directly (e.g. inline custom emoticons); arbitrary HTTP URLs are never fetched.
            let source = ref.token.hasPrefix("mxc://")
                ? try MediaSource.fromUrl(url: ref.token)
                : try MediaSource.fromJson(json: ref.token)
            if let thumbnail {
                return try await client.getMediaThumbnail(mediaSource: source, width: UInt64(thumbnail.width), height: UInt64(thumbnail.height))
            }
            return try await client.getMediaContent(mediaSource: source, progressWatcher: nil)
        } catch { throw ErrorMapper.map(error) }
    }
}
