import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `LinkPreviewPort` over the SDK's `Client.getUrlPreview`: the homeserver fetches the page, so this device never contacts it
/// (docs/matrix/MEDIA.md §3, D148). The SDK sends the authenticated `GET /_matrix/client/v1/media/preview_url` (checked against
/// the dev homeserver by `LinkPreviewContractTests`). A page's picture is the homeserver's own `mxc://` copy, loaded through the
/// ordinary media port.
public final class MatrixLinkPreviewPort: LinkPreviewPort, Sendable {
    private let session: MatrixSessionPort

    public init(session: MatrixSessionPort) { self.session = session }

    public func preview(for url: URL) async throws(HaloError) -> LinkPreview? {
        let client = try await session.signedInClient()
        let json: String?
        do {
            json = try await client.getUrlPreview(url: url.absoluteString, ts: nil)
        } catch { throw ErrorMapper.map(error) }
        guard let json else { return nil }
        return Self.map(json: json, for: url)
    }

    /// The OpenGraph JSON the SDK returns as a preview; the picture's address becomes the media reference every other picture uses.
    static func map(json: String, for url: URL) -> LinkPreview? {
        LinkPreview.parse(json: json, for: url) { mxc in
            (try? MediaSource.fromUrl(url: mxc)).map(TimelineMapper.ref)
        }
    }
}
