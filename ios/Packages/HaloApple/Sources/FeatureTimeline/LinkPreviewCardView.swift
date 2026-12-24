#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The compact card under a message's bubble for its first web link: the site, the title, up to two
/// lines of the description and a small picture, all from the homeserver's preview. Tapping opens the link through the app's own
/// link handling (`openURL`). It exists only once the preview is known: while it loads, when the page has nothing to show and when
/// the request fails, the row shows nothing, no spinner and no error. It doesn't animate in, so Reduce Motion has nothing to tame.
struct LinkPreviewCardView: View {
    let url: URL
    let isOwn: Bool
    let model: TimelineViewModel
    @Environment(\.openURL) private var openURL
    @State private var preview: LinkPreview?
    @State private var imageData: Data?

    init(url: URL, isOwn: Bool, model: TimelineViewModel) {
        self.url = url
        self.isOwn = isOwn
        self.model = model
        // A row scrolled back into view paints the card it already has on its first frame, with no request and no height change.
        let known = model.cachedLinkPreview(for: url)
        _preview = State(initialValue: known)
        _imageData = State(initialValue: known.flatMap { model.cachedLinkPreviewImage(for: $0) })
    }

    var body: some View {
        Group {
            if let preview {
                card(preview)
            } else {
                // Nothing to see, but a view for the task below to hang on (a task on an empty view doesn't run).
                Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
            }
        }
        .task(id: url) {
            guard preview == nil else { return }
            guard let loaded = await model.linkPreview(for: url), !Task.isCancelled else { return }
            imageData = model.cachedLinkPreviewImage(for: loaded)
            preview = loaded
            guard imageData == nil, loaded.image != nil else { return }
            let data = await model.linkPreviewImage(for: loaded)
            if !Task.isCancelled { imageData = data }
        }
    }

    private func card(_ preview: LinkPreview) -> some View {
        let site = preview.siteName ?? url.host ?? url.absoluteString
        return Button { openURL(url) } label: {
            HStack(alignment: .top, spacing: HaloSpacing.s) {
                if let imageData {
                    DecodedImage(imageData, maxPixel: ImagePipeline.Size.listRow) { rendered in
                        rendered.resizable().aspectRatio(contentMode: .fill)
                    } placeholder: { Rectangle().fill(HaloColor.textSecondary.opacity(0.15)) }
                        .frame(width: 64, height: 64)
                        .clipShape(.rect(cornerRadius: HaloRadius.small, style: .continuous))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(site)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(1)
                    if let title = preview.title {
                        Text(title)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                            .lineLimit(2)
                    }
                    if let summary = preview.summary {
                        Text(summary)
                            .font(HaloTypography.caption)
                            .foregroundStyle(HaloColor.textSecondary)
                            .lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(HaloSpacing.s)
            .frame(maxWidth: 320, alignment: .leading)
            .background(HaloBubbleFill(isOwn: isOwn))
            .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
            .haloBackdropBase(cornerRadius: HaloRadius.medium)
            .haloContrastBorder(cornerRadius: HaloRadius.medium)
        }
        .buttonStyle(ScrollFriendlyTapButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(title: preview.title, site: site, summary: preview.summary))
        .accessibilityHint(String(localized: "Opens the link", bundle: .module))
        .accessibilityAddTraits(.isLink)
        .accessibilityIdentifier("link-preview-card")
    }

    /// "Link preview: <title>, <site>. <description>" for VoiceOver.
    static func accessibilityLabel(title: String?, site: String, summary: String?) -> String {
        let head = [title, site].compactMap { $0 }.joined(separator: ", ")
        let label = String(localized: "Link preview: \(head)", bundle: .module)
        guard let summary else { return label }
        return "\(label). \(summary)"
    }
}
#endif
