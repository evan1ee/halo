import Foundation
import HaloFoundation

/// What the homeserver found at a web address: the card under a message (docs/matrix/MEDIA.md §3, D57, D148).
public struct LinkPreview: Sendable, Equatable {
    /// The address that was asked about.
    public let url: URL
    public let title: String?
    public let siteName: String?
    public let summary: String?
    /// The picture the homeserver stored (`og:image`, an `mxc://` address), loaded through the authenticated media API.
    public let image: MediaRef?
    public let imageWidth: Int?
    public let imageHeight: Int?

    public init(url: URL, title: String?, siteName: String?, summary: String?, image: MediaRef?, imageWidth: Int? = nil, imageHeight: Int? = nil) {
        self.url = url
        self.title = title
        self.siteName = siteName
        self.summary = summary
        self.image = image
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
    }

    public static let maxTitleLength = 160
    public static let maxSummaryLength = 400

    /// Reads the OpenGraph JSON a homeserver answers with (`og:title`, `og:description`, `og:site_name`, `og:image` with its
    /// size). `imageRef` turns the `mxc://` address into a media reference (the adapter's job). A page with neither a title nor a
    /// description has nothing to show, so it gives `nil`; so does anything that isn't a JSON object.
    public static func parse(json: String, for url: URL, imageRef: (String) -> MediaRef?) -> LinkPreview? {
        guard let data = json.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        func text(_ key: String, limit: Int) -> String? {
            guard let raw = object[key] as? String else { return nil }
            let collapsed = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !collapsed.isEmpty else { return nil }
            return collapsed.count > limit ? String(collapsed.prefix(limit - 1)) + "…" : collapsed
        }
        func number(_ key: String) -> Int? {
            if let value = object[key] as? Int { return value > 0 ? value : nil }
            if let value = object[key] as? String, let parsed = Int(value) { return parsed > 0 ? parsed : nil }
            return nil
        }
        let title = text("og:title", limit: maxTitleLength)
        let summary = text("og:description", limit: maxSummaryLength)
        guard title != nil || summary != nil else { return nil }
        let image = (object["og:image"] as? String).flatMap { $0.hasPrefix("mxc://") ? imageRef($0) : nil }
        return LinkPreview(
            url: url, title: title, siteName: text("og:site_name", limit: 80), summary: summary, image: image,
            imageWidth: image == nil ? nil : number("og:image:width"), imageHeight: image == nil ? nil : number("og:image:height"))
    }
}

/// Asks the homeserver for a link preview (`GET /_matrix/client/v1/media/preview_url`; the legacy v3 path only on a server
/// without authenticated media). Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol LinkPreviewPort: Sendable {
    /// The preview, or `nil` when the page has nothing to show (a normal answer, not an error). Throws `.network` offline
    /// and the server's refusals (for example a server with previews turned off) mapped to `HaloError`.
    func preview(for url: URL) async throws(HaloError) -> LinkPreview?
}

/// The two Settings switches that decide whether a link preview may be asked for (D148). Both are off until the person turns them on.
public struct LinkPreviewSettings: Sendable, Equatable {
    /// "Link previews": the homeserver may fetch the first web link of a message.
    public var enabled: Bool
    /// "In encrypted chats": only meaningful while `enabled` is on; the homeserver then sees links from end-to-end encrypted chats.
    public var inEncryptedChats: Bool

    public init(enabled: Bool = false, inEncryptedChats: Bool = false) {
        self.enabled = enabled
        self.inEncryptedChats = inEncryptedChats
    }

    /// Whether a link in a room may be sent to the homeserver. A room whose encryption isn't known yet counts as encrypted.
    public func allows(roomIsEncrypted: Bool?) -> Bool {
        guard enabled else { return false }
        return roomIsEncrypted == false || inEncryptedChats
    }
}

/// Finds the web link a message gets a preview for.
public enum LinkPreviewLinks {
    /// The first `http(s)` link in `text` that is worth a preview, or `nil`. Skipped: addresses with a user name or password,
    /// `matrix.to` links (Halo opens those itself, M18-9), KLIPY media (played inline, D98).
    public static func firstLink(in text: String) -> URL? {
        var index = text.startIndex
        while index < text.endIndex {
            guard let start = nextScheme(in: text, from: index) else { return nil }
            let end = text[start...].firstIndex(where: { $0.isWhitespace || "<>\"".contains($0) }) ?? text.endIndex
            index = end
            if let url = candidate(String(text[start..<end])), isPreviewable(url) { return url }
        }
        return nil
    }

    private static func nextScheme(in text: String, from: String.Index) -> String.Index? {
        let rest = text[from...]
        let found = ["https://", "http://"].compactMap { rest.range(of: $0, options: .caseInsensitive)?.lowerBound }
        return found.min()
    }

    /// The link with the punctuation of the sentence around it taken off ("see https://a.org/x." has no final dot; a closing
    /// bracket stays only when the link opened one).
    private static func candidate(_ raw: String) -> URL? {
        var text = Substring(raw)
        while let last = text.last {
            if ".,;:!?'*_".contains(last) {
                text.removeLast()
            } else if last == ")", text.filter({ $0 == "(" }).count < text.filter({ $0 == ")" }).count {
                text.removeLast()
            } else if last == "]", text.filter({ $0 == "[" }).count < text.filter({ $0 == "]" }).count {
                text.removeLast()
            } else if last == "}" {
                text.removeLast()
            } else {
                break
            }
        }
        return URL(string: String(text))
    }

    private static func isPreviewable(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased(), !host.isEmpty, url.user == nil, url.password == nil else { return false }
        if host == "matrix.to" { return false }
        if KlipyLink.mediaURL(in: url.absoluteString) != nil { return false }
        return true
    }
}
