#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Inline video poster card rendered in the timeline.
///
/// Preserves the video's portrait or landscape aspect ratio (`VideoDisplayMetrics.aspectRatio`) so list scrolling never
/// jumps when posters load. Tapping streams the video file to disk and opens the full-screen `VideoPlayerSheet`; while
/// downloading, shows progress and a Cancel button. Optional captions render cleanly beneath the poster.
struct VideoPosterView<Footer: View>: View {
    let row: TimelineRow
    let video: TimelineRow.Video
    let isOpening: Bool
    let model: TimelineViewModel
    let isOwn: Bool
    let bubbleCorners: HaloBubbleCorners
    let senderName: String?
    let showsFooter: Bool
    let open: () -> Void
    let cancel: () -> Void
    let footer: Footer
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        row: TimelineRow,
        video: TimelineRow.Video,
        isOpening: Bool,
        model: TimelineViewModel,
        isOwn: Bool,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil,
        showsFooter: Bool = false,
        open: @escaping () -> Void,
        cancel: @escaping () -> Void,
        @ViewBuilder footer: () -> Footer
    ) {
        self.row = row
        self.video = video
        self.isOpening = isOpening
        self.model = model
        self.isOwn = isOwn
        self.bubbleCorners = bubbleCorners
        self.senderName = senderName
        self.showsFooter = showsFooter
        self.open = open
        self.cancel = cancel
        self.footer = footer()
    }

    private var durationBadge: String? {
        if let duration = video.duration, duration > 0 {
            return AudioPlaybackMath.formatTime(duration)
        }
        if let size = video.size, size > 0 {
            return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
        }
        return nil
    }

    private var openingDetail: String {
        if let size = video.size, size > 0 {
            return String(localized: "Loading… · \(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))", bundle: .module)
        }
        return String(localized: "Loading…", bundle: .module)
    }

    private var posterAccessibilityLabel: String {
        var parts = [String(localized: "Video", bundle: .module)]
        if let duration = video.duration, duration > 0 {
            parts.append(AudioPlaybackMath.spokenTime(duration))
        }
        if let caption = video.caption {
            parts.append(caption)
        }
        return parts.joined(separator: ", ")
    }

    /// Caps portrait video width so 9:16 clips stay compact and legible in the timeline.
    private var maxPosterWidth: CGFloat {
        video.aspectRatio < 0.85 ? 210 : 270
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            posterSurface

            if let caption = video.caption {
                Group {
                    if showsFooter {
                        BubbleBodyAndFooterLayout(
                            forceStacked: dynamicTypeSize.isAccessibilitySize || caption.contains("\n"),
                            maxInlineTextWidth: 110,
                            fillsProposedWidth: true
                        ) {
                            Text(caption)
                                .font(HaloTypography.body)
                                .foregroundStyle(HaloColor.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("video-caption")
                            footer
                        }
                    } else {
                        Text(caption)
                            .font(HaloTypography.body)
                            .foregroundStyle(HaloColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("video-caption")
                    }
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.top, HaloSpacing.s)
                .padding(.bottom, showsFooter ? 7 : HaloSpacing.s)
                .frame(maxWidth: maxPosterWidth, alignment: .leading)
            }
        }
        .background(
            video.caption != nil ? AnyShapeStyle(HaloBubbleFill(isOwn: isOwn)) : AnyShapeStyle(.clear),
            in: bubbleCorners.shape
        )
        .clipShape(bubbleCorners.shape)
        .haloBackdropBase(corners: bubbleCorners, when: video.caption != nil)
        .haloMediaHairline(corners: bubbleCorners)
        .haloContrastBorder(corners: bubbleCorners)
        .opacity(row.status == nil ? 1 : 0.6)
        .accessibilityIdentifier("video-poster-card")
    }

    @ViewBuilder
    private var posterSurface: some View {
        Group {
            if !model.mediaState.showsPreview(of: video) {
                Button {
                    model.mediaState.revealPreview(of: video)
                } label: {
                    VStack(spacing: HaloSpacing.xs) {
                        Image(systemName: "video")
                            .font(HaloTypography.title)
                        Text("Tap to show video", bundle: .module)
                            .font(HaloTypography.meta)
                        if let badge = durationBadge {
                            Text(badge)
                                .font(HaloTypography.caption.monospacedDigit())
                                .foregroundStyle(HaloColor.textSecondary)
                        }
                    }
                    .foregroundStyle(HaloColor.textPrimary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(HaloColor.bgSecondary)
                }
                .buttonStyle(.plain)
                .aspectRatio(video.aspectRatio, contentMode: .fit)
                .frame(maxWidth: maxPosterWidth)
                .accessibilityIdentifier("show-video")
            } else {
                ZStack {
                    if let thumbnail = video.thumbnail {
                        ThumbnailView(image: thumbnail, model: model, corners: HaloBubbleCorners(uniform: 0), isDraggable: false)
                            .allowsHitTesting(false)
                    } else {
                        posterFallback
                    }

                    // Subtle dark scrim for crisp play-button and badge contrast.
                    HaloColor.mediaOverlayBackground.opacity(0.28)
                        .allowsHitTesting(false)

                    if isOpening {
                        openingOverlay
                    } else {
                        playOverlay
                    }
                }
                .aspectRatio(video.aspectRatio, contentMode: .fit)
                .frame(maxWidth: maxPosterWidth)
                .overlay(alignment: .topTrailing) {
                    if !isOpening, let badge = durationBadge {
                        Text(badge)
                            .font(HaloTypography.captionEmphasis.monospacedDigit())
                            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                            .foregroundStyle(HaloColor.mediaOverlayForeground)
                            .padding(.horizontal, HaloSpacing.s)
                            .padding(.vertical, HaloSpacing.xxs)
                            .background(HaloColor.mediaOverlayBackground, in: .capsule)
                            .padding(HaloSpacing.s)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
                .accessibilityElement(children: isOpening ? .contain : .ignore)
                .accessibilityLabel(posterAccessibilityLabel)
                .accessibilityHint(isOpening ? String(localized: "Video is downloading", bundle: .module) : String(localized: "Opens full-screen video player", bundle: .module))
                .accessibilityAddTraits(isOpening ? [] : .isButton)
            }
        }
        .overlay(alignment: .topLeading) {
            if let senderName {
                MediaCornerSenderPill(name: senderName)
                    .padding(HaloSpacing.s)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if video.caption == nil, showsFooter {
                MediaCornerFooterPill { footer }
                    .padding(HaloSpacing.s)
            }
        }
    }

    private var posterFallback: some View {
        ZStack {
            if let hash = video.blurhash, let decoded = BlurHashDecoder.decode(hash, width: 24, height: 24) {
                RGBAPlaceholderImage(width: decoded.width, height: decoded.height, rgba: decoded.rgba)
            } else {
                HaloColor.mediaBackdrop
            }
        }
    }

    private var playOverlay: some View {
        Button(action: open) {
            ZStack {
                Circle()
                    .fill(HaloColor.mediaOverlayBackground)
                    .overlay(Circle().strokeBorder(HaloColor.mediaOverlayForeground.opacity(0.32), lineWidth: 1))
                    .frame(width: 54, height: 54)
                Image(systemName: "play.fill")
                    .font(HaloTypography.title)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(HaloColor.mediaOverlayForeground)
                    .offset(x: 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(ScrollFriendlyTapButtonStyle())
        .accessibilityLabel(String(localized: "Play video", bundle: .module))
        .accessibilityIdentifier("video-play-button")
    }

    private var openingOverlay: some View {
        VStack(spacing: HaloSpacing.s) {
            ProgressView()
                .tint(HaloColor.mediaOverlayForeground)
                .controlSize(.regular)

            Text(openingDetail)
                .font(HaloTypography.captionEmphasis)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .foregroundStyle(HaloColor.mediaOverlayForeground)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Button(action: cancel) {
                Label(String(localized: "Cancel", bundle: .module), systemImage: "xmark")
                    .font(HaloTypography.captionEmphasis)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .foregroundStyle(HaloColor.mediaOverlayForeground)
                    .padding(.horizontal, HaloSpacing.m)
                    .padding(.vertical, HaloSpacing.xs)
                    .background(HaloColor.mediaOverlayBackground, in: .capsule)
                    .overlay(Capsule().strokeBorder(HaloColor.mediaOverlayForeground.opacity(0.28), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Cancel loading video", bundle: .module))
            .accessibilityIdentifier("cancel-open-video")
        }
        .padding(HaloSpacing.m)
        .background(HaloColor.mediaOverlayBackground, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        .padding(HaloSpacing.s)
    }
}

extension VideoPosterView where Footer == EmptyView {
    init(
        row: TimelineRow,
        video: TimelineRow.Video,
        isOpening: Bool,
        model: TimelineViewModel,
        isOwn: Bool,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil,
        open: @escaping () -> Void,
        cancel: @escaping () -> Void
    ) {
        self.init(
            row: row,
            video: video,
            isOpening: isOpening,
            model: model,
            isOwn: isOwn,
            bubbleCorners: bubbleCorners,
            senderName: senderName,
            showsFooter: false,
            open: open,
            cancel: cancel
        ) { EmptyView() }
    }
}
#endif
