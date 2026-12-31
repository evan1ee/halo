#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import PhotosUI
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

struct ThumbnailSize: ViewModifier {
    let isSticker: Bool
    let aspectRatio: Double?
    /// Takes the size it is given (a slice of a photo stack) instead of the picture's shape.
    var fillsSpace = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// The narrowest shape drawn (width ÷ height). A phone screenshot at its own shape is taller than the visible part of the
    /// chat, hiding who sent it and what was said around it; it is cropped here and the viewer shows all of it. Taken from the
    /// announced shape, so the row's height still never changes when the picture loads.
    static let narrowestShape = 0.8

    func body(content: Content) -> some View {
        if isSticker {
            content.frame(width: 160, height: 160)  // 160 pt keeps a sticker from filling the screen
        } else if fillsSpace {
            Color.clear.overlay { content }.contentShape(.rect)
        } else {
            // The box has the announced shape (4:3 when the event has none) whether the placeholder or the picture is in it, so a
            // row never changes height when its picture loads: a lazy list that has to re-measure a row while it is being scrolled
            // to the newest message drops its measurements and lands near the top of the room.
            Color.clear
                .aspectRatio(max(aspectRatio ?? 4 / 3, Self.narrowestShape), contentMode: .fit)
                .frame(maxWidth: horizontalSizeClass == .regular ? 340 : .infinity)
                .overlay { content }
                .contentShape(.rect)
        }
    }
}

struct ThumbnailView: View {
    /// A photo in a stack fills the slice it is given; a closed slice has no room for words.
    enum Slice { case open, closed }

    let image: TimelineRow.Image
    let model: TimelineViewModel
    var isSticker = false
    var corners: HaloBubbleCorners = HaloBubbleCorners(uniform: 12)
    var slice: Slice?
    /// Off for the still of a file or a video, which isn't the thing itself.
    var isDraggable = true
    var onOpen: (() -> Void)?
    @State private var data: Data?
    /// An animated sticker's full file, played in place of the still thumbnail.
    @State private var animated: Data?
    /// The download finished without a usable picture (missing on the server, offline, not an image): no endless spinner.
    @State private var failed = false
    @State private var attempt = 0

    init(
        image: TimelineRow.Image,
        model: TimelineViewModel,
        isSticker: Bool = false,
        corners: HaloBubbleCorners = HaloBubbleCorners(uniform: 12),
        slice: Slice? = nil,
        isDraggable: Bool = true,
        onOpen: (() -> Void)? = nil
    ) {
        self.image = image
        self.model = model
        self.isSticker = isSticker
        self.corners = corners
        self.slice = slice
        self.isDraggable = isDraggable
        self.onOpen = onOpen
        // A rebuilt view (scrolled back into view, list reset) paints the picture already loaded, on its first frame.
        _data = State(initialValue: model.mediaState.cachedThumbnail(for: image))
    }

    var body: some View {
        Group {
            #if canImport(UIKit)
            if !isSticker, !model.mediaState.showsPreview(of: image) {
                // The account's media preview setting asks for a tap first; nothing is downloaded until then.
                Button { model.mediaState.revealPreview(of: image) } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "photo").font(.title2)
                        if slice != .closed { Text("Tap to show photo", bundle: .module).font(.footnote) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.secondary.opacity(0.15))
                    .haloBackdropBase(cornerRadius: 0)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("show-photo")
            } else if let animated {
                AnimatedStickerView(data: animated).allowsHitTesting(false)
            } else if let data {
                // A photo fills its box (cropped when the event announced no size; the viewer shows all of it); a sticker fits.
                let renderedImage = DecodedImage(data, maxPixel: isSticker ? ImagePipeline.Size.sticker : ImagePipeline.Size.timeline) { rendered in
                    rendered.resizable().aspectRatio(contentMode: isSticker ? .fit : .fill)
                } placeholder: { Rectangle().fill(.secondary.opacity(0.2)) }
                if let onOpen, !isSticker {
                    Button(action: onOpen) { renderedImage }
                        .buttonStyle(ScrollFriendlyTapButtonStyle())
                        .accessibilityLabel(String(localized: "Image", bundle: .module))
                } else {
                    renderedImage
                }
            } else if failed {
                Button { failed = false; attempt += 1 } label: {
                    VStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle").font(.title2)
                        if slice != .closed {
                            Text(isSticker ? String(localized: "Sticker couldn't be loaded", bundle: .module) : String(localized: "Photo couldn't be loaded", bundle: .module)).font(.footnote)
                            Text("Tap to try again", bundle: .module).font(.caption2)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.secondary.opacity(0.15))
                    .haloBackdropBase(cornerRadius: 0)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("media-failed")
            } else {
                ZStack {
                    if let hash = image.blurhash, let decoded = BlurHashDecoder.decode(hash, width: 24, height: 24) {
                        RGBAPlaceholderImage(width: decoded.width, height: decoded.height, rgba: decoded.rgba)
                    } else {
                        Rectangle().fill(.secondary.opacity(0.2))
                    }
                    if slice != .closed {
                        ProgressView()
                            .tint(HaloColor.mediaOverlayForeground)
                            .padding(HaloSpacing.s)
                            .background(HaloColor.mediaOverlayBackground, in: .circle)
                    }
                }
            }
            #else
            Rectangle().fill(.secondary.opacity(0.2))
            #endif
        }
        .modifier(ThumbnailSize(isSticker: isSticker, aspectRatio: image.aspectRatio, fillsSpace: slice != nil))
        .clipShape(isSticker ? AnyShape(Rectangle()) : AnyShape(corners.shape))
        #if canImport(UIKit)
        .modifier(OptionalPhotoDragModifier(data: draggedData))
        #endif
        .task(id: LoadKey(shown: model.mediaState.showsPreview(of: image), attempt: attempt)) {
            guard isSticker || model.mediaState.showsPreview(of: image) else { return }
            let loaded = await model.mediaState.thumbnail(for: image)
            guard !Task.isCancelled else { return }
            // A failed reload never blanks a picture that is already showing.
            if let loaded { data = loaded }
            #if canImport(UIKit)
            failed = data.flatMap(UIImage.init(data:)) == nil
            // A sticker may be a GIF or animated WebP: fetch the whole file and play it, unless motion is reduced.
            if isSticker, !failed, StickerImage.motionAllowed, let full = await model.mediaState.stickerContent(for: image), StickerImage.isAnimated(full) {
                animated = full
            }
            #endif
        }
    }

    private var draggedData: Data? {
        let isShown = isDraggable && !failed && model.mediaState.showsPreview(of: image)
        return isShown && TimelineDragExtractor.allowsPhotoDrag(isSticker: isSticker, hasImageData: data != nil) ? data : nil
    }

    private struct LoadKey: Equatable {
        let shown: Bool
        let attempt: Int
    }
}

struct FileTileView<Footer: View>: View {
    let file: TimelineRow.FileTile
    let isOpening: Bool
    let model: TimelineViewModel
    let isOwn: Bool
    let bubbleCorners: HaloBubbleCorners
    let senderName: String?
    let showsFooter: Bool
    let open: () -> Void
    let cancel: () -> Void
    let footer: Footer

    init(
        file: TimelineRow.FileTile,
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
        self.file = file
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

    private var symbol: String {
        switch file.kind {
        case .audio: "waveform"
        case .video: "play.rectangle"
        default: "doc"
        }
    }

    private var openingDetail: String {
        if let size = file.size {
            return String(localized: "Opening… · \(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))", bundle: .module)
        }
        return String(localized: "Opening…", bundle: .module)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            if let senderName {
                BubbleEmbeddedSenderLabel(name: senderName)
            }
            if let thumbnail = file.thumbnail {
                Button(action: open) {
                    ThumbnailView(image: thumbnail, model: model, isDraggable: false)
                        .overlay {
                            if isOpening {
                                ProgressView()
                                    .tint(HaloColor.mediaOverlayForeground)
                                    .padding(HaloSpacing.s)
                                    .background(HaloColor.mediaOverlayBackground, in: .circle)
                            } else {
                                Image(systemName: "play.circle.fill")
                                    .font(.largeTitle)
                                    .imageScale(.large)
                                    .foregroundStyle(HaloColor.mediaOverlayForeground)
                                    .shadow(radius: 4)
                            }
                        }
                }
                .buttonStyle(.plain)
                .disabled(isOpening)
                .accessibilityLabel(file.name)
                .accessibilityHint(String(localized: "Opens the file", bundle: .module))
            }
            HStack(spacing: 10) {
                Button(action: open) {
                    HStack(spacing: 10) {
                        if isOpening { ProgressView() } else { Image(systemName: symbol).font(.title2) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.name).font(.subheadline).lineLimit(2)
                            if isOpening {
                                Text(openingDetail).font(.caption).foregroundStyle(.secondary)
                            } else if !file.detail.isEmpty {
                                Text(file.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(isOpening)
                .accessibilityLabel(file.name)
                .accessibilityHint(isOpening ? String(localized: "Opening file", bundle: .module) : String(localized: "Opens the file", bundle: .module))

                if isOpening {
                    Spacer(minLength: 4)
                    Button(action: cancel) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Cancel opening \(file.name)", bundle: .module))
                    .accessibilityIdentifier("cancel-open-file")
                }
            }
            if showsFooter {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    footer
                }
            }
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.top, senderName != nil ? 7 : 10)
        .padding(.bottom, showsFooter ? 7 : 10)
        .frame(maxWidth: 260, alignment: .leading)
        .background(HaloBubbleFill(isOwn: isOwn), in: bubbleCorners.shape)
        .haloBackdropBase(corners: bubbleCorners)
        .haloContrastBorder(corners: bubbleCorners)
        .modifier(OptionalFileDragModifier(file: file, model: model))
    }
}

extension FileTileView where Footer == EmptyView {
    init(
        file: TimelineRow.FileTile,
        isOpening: Bool,
        model: TimelineViewModel,
        isOwn: Bool,
        bubbleCorners: HaloBubbleCorners = .uniform,
        senderName: String? = nil,
        open: @escaping () -> Void,
        cancel: @escaping () -> Void
    ) {
        self.init(
            file: file,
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

private struct OptionalFileDragModifier: ViewModifier {
    let file: TimelineRow.FileTile
    let model: TimelineViewModel

    func body(content: Content) -> some View {
        if TimelineDragExtractor.allowsFileDrag(size: file.size) {
            content.haloDraggable(cornerRadius: HaloRadius.bubble) {
                DraggedTimelineFile(filename: file.name) { try await model.mediaState.downloadFileToTemp(file) }
            }
        } else {
            content
        }
    }
}

#if canImport(UIKit)
/// A KLIPY GIF or sticker sent as a link: played inline without a bubble, at most 220 pt,
/// loaded straight from KLIPY. Until it loads (or if it can't) the link is shown as text.
struct KlipyMessageMedia: View {
    let url: URL
    let model: TimelineViewModel
    var corners: HaloBubbleCorners = .uniform
    @State private var aspect: Double?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        AsyncAnimatedImage(id: "\(url.absoluteString)#\(attempt)", maxPixelSize: 660, load: { [model, url] in await model.klipyMedia(url) }) {
            corners.shape
                .fill(HaloColor.textSecondary.opacity(0.12))
                .overlay {
                    if failed {
                        // Tap to try again; a plain Button lets vertical list scrolls pass through without blocking.
                        Button { failed = false; attempt += 1 } label: {
                            Label(String(localized: "GIF didn't load. Tap to retry", bundle: .module), systemImage: "arrow.clockwise")
                                .font(HaloTypography.caption)
                                .foregroundStyle(HaloColor.textSecondary)
                                .padding(HaloSpacing.s)
                        }
                        .buttonStyle(.plain)
                    } else {
                        ProgressView()
                    }
                }
        }
        .frame(width: 220, height: 220 / max(0.5, min(2, aspect ?? 1)))
        .clipShape(corners.shape)
        .task(id: attempt) {
            guard let data = await model.klipyMedia(url) else { failed = true; return }
            aspect = KlipyMessageMedia.aspectRatio(data)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(failed ? String(localized: "GIF from KLIPY, didn't load", bundle: .module) : String(localized: "GIF from KLIPY", bundle: .module))
        .accessibilityIdentifier("klipy-message-media")
        .accessibilityValue(aspect != nil ? String(localized: "loaded", bundle: .module) : failed ? String(localized: "failed", bundle: .module) : String(localized: "loading", bundle: .module))
        .accessibilityAddTraits(failed ? .isButton : [])
    }

    /// Reads the size from the same file (the catalog's memory cache serves both, so it is downloaded once).
    static func aspectRatio(_ data: Data) -> Double? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double, width > 0, height > 0
        else { return nil }
        return width / height
    }
}
#endif
#endif
