#if canImport(SwiftUI)
import AVKit
import SwiftUI

/// A page of `PagedPhotoViewer` for what isn't a photo: a video or audio file with playback controls, a document in Quick Look. The item the person tapped opens by itself; one reached by swiping waits for its button, so swiping past a
/// large video never downloads it.
struct PagedFilePage: View {
    let item: PagedMediaItem
    let isCurrent: Bool
    let opensItself: Bool
    let showsControls: Bool
    var bottomInset: CGFloat = 56
    let fileURL: URL?
    let load: @Sendable (PagedMediaItem) async -> URL?
    let onLoaded: @MainActor (URL) -> Void
    let onSingleTap: () -> Void

    @State private var requested = false
    @State private var loadFailed = false
    @State private var playback = FilePlayback()

    var body: some View {
        Group {
            if playback.failed, let fileURL {
                unplayable(fileURL)
            } else if let fileURL {
                content(fileURL)
            } else if loadFailed {
                failure
            } else if requested {
                loading
            } else {
                offer
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { if opensItself, fileURL == nil, !loadFailed { requested = true } }
        .task(id: requested) {
            guard requested, fileURL == nil else { return }
            let loaded = await load(item)
            if Task.isCancelled {
                if let loaded { PagedPhotoViewer.removeTemporaryFolder(of: loaded) }
                return
            }
            if let loaded { onLoaded(loaded) } else { loadFailed = true }
            requested = false
        }
        .onChange(of: isCurrent) { _, current in if !current { playback.pause() } }
        .onDisappear { playback.stop() }
    }

    @ViewBuilder private func content(_ url: URL) -> some View {
        switch item.kind {
        case .video:
            video
                .modifier(startsWhenCurrent(url))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("viewer-video")
        case .audio:
            VStack(spacing: HaloSpacing.xl) {
                heading
                PlaybackControls(playback: playback)
            }
            .modifier(startsWhenCurrent(url))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("viewer-audio")
        case .file, .photo:
            #if canImport(UIKit) && canImport(QuickLook)
            QuickLookPage(url: url)
                .padding(.bottom, bottomInset)
                .accessibilityIdentifier("viewer-file")
            #else
            heading
            #endif
        }
    }

    /// The caption lies over the page's end; the playback controls stay above it.
    private static let captionHeight: CGFloat = 56

    /// The picture is drawn by a plain player layer: inside a paged view `AVPlayerViewController` leaves its own layer out
    /// until it is touched, so the video played with a black picture.
    private var video: some View {
        VStack(spacing: HaloSpacing.s) {
            Group {
                if let player = playback.player {
                    #if canImport(UIKit)
                    PlayerLayerView(player: player)
                    #else
                    VideoPlayer(player: player)
                    #endif
                } else {
                    Color.clear
                }
            }
            .overlay { if !playback.ready { loading } }
            .contentShape(.rect)
            .onTapGesture(perform: onSingleTap)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(playback.ready ? item.title : String(localized: "Loading \(item.title)", bundle: .module))
            if showsControls {
                PlaybackControls(playback: playback, inOneRow: true)
                    .padding(.bottom, bottomInset)
            }
        }
    }

    private func startsWhenCurrent(_ url: URL) -> StartsWhenCurrent {
        StartsWhenCurrent(isCurrent: isCurrent) { playback.start(url) }
    }

    private var loading: some View {
        ProgressView()
            .tint(HaloColor.mediaOverlayForeground)
            .accessibilityLabel(String(localized: "Loading \(item.title)", bundle: .module))
    }

    private var heading: some View {
        VStack(spacing: HaloSpacing.m) {
            Image(systemName: item.fallbackSymbol)
                .font(.largeTitle)
                .foregroundStyle(HaloColor.mediaOverlayForeground.opacity(0.85))
                .accessibilityHidden(true)
            Text(item.title)
                .font(HaloTypography.headline)
                .foregroundStyle(HaloColor.mediaOverlayForeground)
                .multilineTextAlignment(.center)
                .padding(.horizontal, HaloSpacing.l)
        }
        .contentShape(.rect)
        .onTapGesture(perform: onSingleTap)
    }

    private var offer: some View {
        VStack(spacing: HaloSpacing.l) {
            heading
            Button {
                requested = true
            } label: {
                if item.kind == .file {
                    Label(String(localized: "Open", bundle: .module), systemImage: "doc")
                } else {
                    Label(String(localized: "Play", bundle: .module), systemImage: "play.fill")
                }
            }
            .buttonStyle(.haloPrimary(.compact))
            .accessibilityIdentifier("viewer-open")
        }
    }

    private var failure: some View {
        ContentUnavailableView {
            Label(String(localized: "Couldn't load this file", bundle: .module), systemImage: "exclamationmark.triangle")
                .foregroundStyle(HaloColor.mediaOverlayForeground)
        } description: {
            Text("Check your connection and try again.", bundle: .module)
                .foregroundStyle(HaloColor.mediaOverlayForeground.opacity(0.8))
        } actions: {
            Button(String(localized: "Try again", bundle: .module)) {
                loadFailed = false
                requested = true
            }
            .buttonStyle(.haloPrimary(.compact))
        }
    }

    private func unplayable(_ url: URL) -> some View {
        ContentUnavailableView {
            Label(String(localized: "Can't play this file", bundle: .module), systemImage: "exclamationmark.triangle")
                .foregroundStyle(HaloColor.mediaOverlayForeground)
        } description: {
            Text("This format can't be played here. You can still share the file.", bundle: .module)
                .foregroundStyle(HaloColor.mediaOverlayForeground.opacity(0.8))
        } actions: {
            ShareLink(item: url) {
                Label(String(localized: "Share file", bundle: .module), systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.haloPrimary(.compact))
        }
    }
}

/// Playback begins once the page is the one on screen: the pages beside it exist already.
private struct StartsWhenCurrent: ViewModifier {
    let isCurrent: Bool
    let start: () -> Void

    func body(content: Content) -> some View {
        content
            .onAppear { if isCurrent { start() } }
            .onChange(of: isCurrent) { _, current in if current { start() } }
    }
}

/// Play or pause, the position and the length of a video or audio file; `inOneRow` leaves the height to the picture.
private struct PlaybackControls: View {
    let playback: FilePlayback
    var inOneRow = false

    var body: some View {
        let layout = inOneRow ? AnyLayout(HStackLayout(spacing: HaloSpacing.m)) : AnyLayout(VStackLayout(spacing: HaloSpacing.l))
        layout {
            if inOneRow { playButton }
            position
            if !inOneRow { playButton }
        }
        .padding(.horizontal, inOneRow ? HaloSpacing.l : HaloSpacing.xl)
    }

    private var position: some View {
        VStack(spacing: HaloSpacing.xs) {
            Slider(value: Binding(get: { min(playback.time, length) }, set: { playback.seek(to: $0) }), in: 0...length) {
                Text("Position", bundle: .module)
            }
            .tint(HaloColor.mediaOverlayForeground)
            .disabled(playback.duration <= 0)
            .accessibilityValue(Self.clock(playback.time))
            HStack {
                Text(Self.clock(playback.time))
                Spacer()
                Text(Self.clock(playback.duration))
            }
            .font(HaloTypography.caption.monospacedDigit())
            .foregroundStyle(HaloColor.mediaOverlayForeground.opacity(0.8))
            .accessibilityHidden(true)
        }
        .frame(maxWidth: inOneRow ? .infinity : 420)
    }

    private var playButton: some View {
        Button { playback.toggle() } label: {
            Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                .font(.title)
                .foregroundStyle(HaloColor.mediaOverlayForeground)
                .frame(width: inOneRow ? 44 : 64, height: inOneRow ? 44 : 64)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playback.isPlaying ? String(localized: "Pause", bundle: .module) : String(localized: "Play", bundle: .module))
        .accessibilityIdentifier("viewer-play")
    }

    private var length: Double { max(playback.duration, 0.1) }

    private static func clock(_ seconds: Double) -> String {
        Duration.seconds(max(0, seconds.rounded(.down))).formatted(.time(pattern: .minuteSecond))
    }
}

#if canImport(UIKit)
/// Shows a player's picture, without controls.
private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> LayerView {
        let view = LayerView()
        view.playerLayer?.videoGravity = .resizeAspect
        view.playerLayer?.player = player
        return view
    }

    func updateUIView(_ view: LayerView, context: Context) {
        if view.playerLayer?.player !== player { view.playerLayer?.player = player }
    }

    final class LayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }
    }
}
#endif
#endif
