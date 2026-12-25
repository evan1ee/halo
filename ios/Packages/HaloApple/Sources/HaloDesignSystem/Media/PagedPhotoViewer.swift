#if canImport(SwiftUI)
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Item shown in Halo's single shared full-screen paged media viewer.
public struct PagedMediaItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let caption: String?
    public let fallbackSymbol: String
    public let kind: Kind

    public enum Kind: Hashable, Sendable { case photo, video, audio, file }
    public var isImage: Bool { kind == .photo }

    public init(id: String, title: String, caption: String? = nil, fallbackSymbol: String = "photo", kind: Kind = .photo) {
        self.id = id
        self.title = title
        self.caption = caption
        self.fallbackSymbol = fallbackSymbol
        self.kind = kind
    }
}

/// Shared full-screen paged photo & media viewer used by both Timeline and Global Media Gallery.
/// Supports VisionKit Live Text / Subject Lift / Visual Look Up, swipe-down dismiss, tap-to-hide chrome,
/// Save to Photos, Copy, Share, and optional Halo-native actions (Reply, React, Save as Sticker, Jump to Message).
/// Videos and audio play here and documents show here (`PagedFilePage`).
/// Full-size photos are read and decoded straight from disk so viewing or swiping never holds whole files in memory.
public struct PagedPhotoViewer: View {
    private let items: [PagedMediaItem]
    private let initialID: String
    @State private var currentID: String
    @State private var isExporting = false
    @State private var exportedURL: URL?
    @State private var showsChrome = true
    @State private var isZoomed = false
    @State private var dragOffset: CGFloat = 0
    @State private var loadedFileByID: [String: URL] = [:]
    @State private var isDismissed = false
    @State private var bottomChromeHeight: CGFloat = 56
    @State private var toastMessage: String?
    @State private var toastTask: Task<Void, Never>?
    @FocusState private var viewerFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.saveToPhotos) private var saveToPhotos

    private let loadImageFile: @Sendable (PagedMediaItem) async -> URL?
    private let exportItem: @Sendable (PagedMediaItem) async -> URL?
    private let onJumpToMessage: ((PagedMediaItem) -> Void)?
    private let onReply: ((PagedMediaItem) -> Void)?
    private let onReact: ((PagedMediaItem, String) -> Void)?
    private let onSaveAsSticker: ((Data, String) -> Void)?

    private static let quickReactions = ["👍", "❤️", "😂", "😮", "😢", "🔥"]

    public init(
        items: [PagedMediaItem],
        initialID: String,
        loadImageFile: @escaping @Sendable (PagedMediaItem) async -> URL?,
        exportItem: @escaping @Sendable (PagedMediaItem) async -> URL?,
        onJumpToMessage: ((PagedMediaItem) -> Void)? = nil,
        onReply: ((PagedMediaItem) -> Void)? = nil,
        onReact: ((PagedMediaItem, String) -> Void)? = nil,
        onSaveAsSticker: ((Data, String) -> Void)? = nil
    ) {
        self.items = items
        self.initialID = initialID
        _currentID = State(initialValue: initialID)
        self.loadImageFile = loadImageFile
        self.exportItem = exportItem
        self.onJumpToMessage = onJumpToMessage
        self.onReply = onReply
        self.onReact = onReact
        self.onSaveAsSticker = onSaveAsSticker
    }

    private var currentIndex: Int {
        items.firstIndex(where: { $0.id == currentID }) ?? 0
    }

    private var currentItem: PagedMediaItem? {
        guard !items.isEmpty else { return nil }
        return items[currentIndex]
    }

    private var currentFileURL: URL? {
        guard let id = currentItem?.id else { return nil }
        return loadedFileByID[id]
    }

    private var dismissProgress: CGFloat {
        min(max(dragOffset / 240, 0), 1)
    }

    private func stepItem(by delta: Int) -> KeyPress.Result {
        guard !items.isEmpty else { return .ignored }
        let target = currentIndex + delta
        guard items.indices.contains(target) else { return .ignored }
        HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) {
            currentID = items[target].id
        }
        return .handled
    }

    public var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                HaloColor.mediaBackdrop
                    .opacity(Double(1 - dismissProgress * 0.6))
                    .ignoresSafeArea()

                TabView(selection: $currentID) {
                    ForEach(items) { item in
                        page(item).tag(item.id)
                    }
                }
                #if os(iOS)
                .tabViewStyle(.page(indexDisplayMode: .never))
                #endif
                .offset(y: dragOffset)
                .scaleEffect(reduceMotion ? 1 : (1 - dismissProgress * 0.12))
                .simultaneousGesture(swipeDownToDismissGesture)

                if let toastMessage {
                    Text(toastMessage)
                        .font(HaloTypography.caption.weight(.semibold))
                        .foregroundStyle(HaloColor.mediaOverlayForeground)
                        .padding(.horizontal, HaloSpacing.m)
                        .padding(.vertical, HaloSpacing.s)
                        .haloOverlayPillBackground()
                        .environment(\.colorScheme, .dark)
                        .padding(.bottom, showsChrome ? 92 : 36)
                        .transition(HaloMotion.slide(from: .bottom, reduceMotion: reduceMotion))
                        .zIndex(2)
                }

                if showsChrome {
                    bottomChrome
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { newHeight in
                            bottomChromeHeight = max(56, newHeight)
                        }
                        .transition(HaloMotion.slide(from: .bottom, reduceMotion: reduceMotion))
                }
            }
            .navigationTitle(
                items.count > 1
                    ? String(localized: "\(currentIndex + 1) of \(items.count)", bundle: .module)
                    : (currentItem?.title ?? String(localized: "Media", bundle: .module))
            )
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(showsChrome ? .visible : .hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarVisibility(showsChrome ? .visible : .hidden, for: .navigationBar)
            .statusBarHidden(!showsChrome)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(String(localized: "Close", bundle: .module))
                    .accessibilityIdentifier("photo-viewer-done")
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if let currentItem, let onJumpToMessage {
                        Button {
                            dismiss()
                            onJumpToMessage(currentItem)
                        } label: {
                            Image(systemName: "arrow.uturn.right.circle")
                        }
                        .accessibilityLabel(String(localized: "Jump to message", bundle: .module))
                    }
                    if let shareURL = exportedURL ?? currentFileURL {
                        ShareLink(item: shareURL) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel(String(localized: "Share media", bundle: .module))
                    } else if let currentItem {
                        Button {
                            let target = currentItem
                            isExporting = true
                            Task {
                                let url = await exportItem(target)
                                if isDismissed || currentID != target.id {
                                    if let url { Self.removeTemporaryFolder(of: url) }
                                } else {
                                    if let previous = exportedURL, previous != url {
                                        Self.removeTemporaryFolder(of: previous)
                                    }
                                    exportedURL = url
                                }
                                isExporting = false
                            }
                        } label: {
                            if isExporting {
                                ProgressView().tint(HaloColor.mediaOverlayForeground)
                            } else {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                        .disabled(isExporting)
                        #if os(iOS)
                        .hoverEffect(.highlight)
                        #endif
                        .accessibilityLabel(String(localized: "Export media", bundle: .module))
                    }
                    #if canImport(UIKit)
                    if currentItem?.isImage == true, currentFileURL != nil {
                        Menu {
                            Button(String(localized: "Save to Photos", bundle: .module), systemImage: "square.and.arrow.down") {
                                Task { await saveCurrentToPhotos() }
                            }
                            Button(String(localized: "Copy Photo", bundle: .module), systemImage: "doc.on.doc") {
                                Task { await copyCurrentPhoto() }
                            }
                            if let onSaveAsSticker, let url = currentFileURL, let item = currentItem {
                                Divider()
                                Button(String(localized: "Save as Sticker", bundle: .module), systemImage: "face.smiling") {
                                    if let data = try? Data(contentsOf: url) {
                                        onSaveAsSticker(data, item.caption ?? item.title)
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .labelStyle(.iconOnly)
                        .accessibilityLabel(String(localized: "More actions", bundle: .module))
                    }
                    #endif
                }
            }
            .onChange(of: currentID) {
                if let url = exportedURL { Self.removeTemporaryFolder(of: url) }
                exportedURL = nil
                isExporting = false
                isZoomed = false
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($viewerFocused)
        .onKeyPress(.leftArrow) { stepItem(by: -1) }
        .onKeyPress(.rightArrow) { stepItem(by: 1) }
        .onKeyPress(.escape) { dismiss(); return .handled }
        .presentationDragIndicator(.visible)
        #if canImport(UIKit)
        .turnsWithPhone()
        #endif
        .onAppear {
            isDismissed = false
            viewerFocused = true
        }
        .onDisappear {
            isDismissed = true
            toastTask?.cancel()
            for url in loadedFileByID.values { Self.removeTemporaryFolder(of: url) }
            loadedFileByID.removeAll()
            if let url = exportedURL { Self.removeTemporaryFolder(of: url) }
            exportedURL = nil
        }
    }

    @ViewBuilder private func page(_ item: PagedMediaItem) -> some View {
        if item.isImage {
            PagedPhotoPage(
                item: item,
                existingFileURL: loadedFileByID[item.id],
                loadImageFile: loadImageFile,
                onLoaded: { keep($0, for: item) },
                onSingleTap: toggleChrome,
                onZoomChange: { zoomed in
                    isZoomed = zoomed
                }
            )
        } else {
            PagedFilePage(
                item: item,
                isCurrent: item.id == currentID,
                opensItself: item.id == initialID,
                showsControls: showsChrome,
                bottomInset: showsChrome ? bottomChromeHeight : 0,
                fileURL: loadedFileByID[item.id],
                load: exportItem,
                onLoaded: { keep($0, for: item) },
                onSingleTap: toggleChrome
            )
        }
    }

    private func keep(_ url: URL, for item: PagedMediaItem) {
        if isDismissed {
            Self.removeTemporaryFolder(of: url)
            return
        }
        if let previous = loadedFileByID[item.id], previous != url {
            Self.removeTemporaryFolder(of: previous)
        }
        loadedFileByID[item.id] = url
    }

    private func toggleChrome() {
        HaloMotion.animate(HaloMotion.gentle(reduceMotion: reduceMotion)) {
            showsChrome.toggle()
        }
    }

    /// An open document scrolls up and down itself, so a downward swipe reads it instead of closing the viewer.
    private var swipeDismisses: Bool { !isZoomed && !(currentItem?.kind == .file && currentFileURL != nil) }

    @ViewBuilder
    private var bottomChrome: some View {
        VStack(spacing: HaloSpacing.s) {
            if let currentItem, currentItem.isImage || onReply != nil || onReact != nil {
                HStack(spacing: HaloSpacing.l) {
                    if let onReply {
                        Button {
                            dismiss()
                            onReply(currentItem)
                        } label: {
                            Image(systemName: "arrowshape.turn.up.left")
                                .font(.body.weight(.medium))
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(String(localized: "Reply", bundle: .module))
                    }

                    if let onReact {
                        Menu {
                            ForEach(Self.quickReactions, id: \.self) { emoji in
                                Button(emoji) {
                                    onReact(currentItem, emoji)
                                    showToast(String(localized: "Reacted \(emoji)", bundle: .module))
                                }
                            }
                        } label: {
                            Image(systemName: "face.smiling")
                                .font(.body.weight(.medium))
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(String(localized: "React", bundle: .module))
                    }

                    #if canImport(UIKit)
                    if currentItem.isImage, let url = currentFileURL {
                        Button {
                            Task { await saveCurrentToPhotos() }
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                                .font(.body.weight(.medium))
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(String(localized: "Save to Photos", bundle: .module))

                        if let onSaveAsSticker {
                            Button {
                                if let data = try? Data(contentsOf: url) {
                                    onSaveAsSticker(data, currentItem.caption ?? currentItem.title)
                                }
                            } label: {
                                Image(systemName: "sparkles.rectangle.stack")
                                    .font(.body.weight(.medium))
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel(String(localized: "Save as Sticker", bundle: .module))
                        }
                    }
                    #endif
                }
                .foregroundStyle(HaloColor.mediaOverlayForeground)
                .padding(.horizontal, HaloSpacing.m)
                .padding(.vertical, HaloSpacing.xxs)
                .haloOverlayPillBackground()
                .environment(\.colorScheme, .dark)
            }

            if let caption = currentItem?.caption, !caption.isEmpty {
                Text(caption)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.mediaOverlayForeground)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.vertical, HaloSpacing.s)
                    .frame(maxWidth: .infinity)
                    .background(HaloColor.mediaOverlayBackground)
            }
        }
    }

    private var swipeDownToDismissGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard swipeDismisses else { return }
                guard value.translation.height > 0, value.translation.height > abs(value.translation.width) else { return }
                dragOffset = value.translation.height
            }
            .onEnded { value in
                guard swipeDismisses else {
                    dragOffset = 0
                    return
                }
                let shouldDismiss = value.translation.height > 110 || value.predictedEndTranslation.height > 320
                if shouldDismiss && value.translation.height > abs(value.translation.width) {
                    dismiss()
                } else {
                    HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) {
                        dragOffset = 0
                    }
                }
            }
    }

    #if canImport(UIKit)
    private func copyCurrentPhoto() async {
        guard let url = currentFileURL,
              let image = await ImagePipeline.decode(fileURL: url, maxPixel: ImagePipeline.Size.viewer) else { return }
        UIPasteboard.general.image = image
        showToast(String(localized: "Copied", bundle: .module))
    }

    private func saveCurrentToPhotos() async {
        guard let url = currentFileURL else { return }
        let outcome = await saveToPhotos(url, kind: .photo)
        showToast(SaveToPhotosAction.message(for: outcome, kind: .photo))
    }
    #endif

    nonisolated public static func removeTemporaryFolder(of url: URL) {
        let folder = url.deletingLastPathComponent()
        let name = folder.lastPathComponent
        guard name.hasPrefix("halo-viewer-")
            || name.hasPrefix("halo-photo-")
            || name.hasPrefix("halo-global-gallery-")
            || name.hasPrefix("halo-gallery-")
        else { return }
        try? FileManager.default.removeItem(at: folder)  // best-effort: temporary viewer/gallery copy
    }

    private func showToast(_ message: String) {
        toastTask?.cancel()
        HaloMotion.animate(HaloMotion.gentle(reduceMotion: reduceMotion)) {
            toastMessage = message
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            HaloMotion.animate(HaloMotion.gentle(reduceMotion: reduceMotion)) {
                toastMessage = nil
            }
        }
    }
}

private struct PagedPhotoPage: View {
    let item: PagedMediaItem
    let existingFileURL: URL?
    let loadImageFile: @Sendable (PagedMediaItem) async -> URL?
    let onLoaded: @MainActor (URL) -> Void
    let onSingleTap: () -> Void
    let onZoomChange: (Bool) -> Void

    @State private var fileURL: URL?
    @State private var isLoading = false
    @State private var loadFailed = false
    @State private var reloadToken = 0
    #if canImport(UIKit)
    /// The photo decoded off the main thread straight from disk, at most `ImagePipeline.Size.viewer` on the long side.
    @State private var viewerImage: UIImage?
    #endif

    private struct LoadKey: Equatable {
        let id: String
        let token: Int
    }

    var body: some View {
        Group {
            #if canImport(UIKit)
            if let image = viewerImage {
                ZoomableImageView(
                    image: image,
                    onSingleTap: onSingleTap,
                    onZoomChange: onZoomChange
                )
            } else if isLoading {
                ProgressView()
                    .tint(HaloColor.mediaOverlayForeground)
                    .accessibilityLabel(String(localized: "Loading photo", bundle: .module))
            } else if loadFailed {
                errorView
            } else {
                fallbackView
            }
            #else
            fallbackView
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: LoadKey(id: item.id, token: reloadToken)) {
            loadFailed = false
            if let cachedURL = fileURL ?? existingFileURL {
                fileURL = cachedURL
                #if canImport(UIKit)
                if viewerImage == nil {
                    isLoading = true
                    viewerImage = await ImagePipeline.decode(fileURL: cachedURL, maxPixel: ImagePipeline.Size.viewer)
                    loadFailed = viewerImage == nil
                    isLoading = false
                }
                #endif
                return
            }
            isLoading = true
            let loaded = await loadImageFile(item)
            if Task.isCancelled {
                if let loaded { PagedPhotoViewer.removeTemporaryFolder(of: loaded) }
                isLoading = false
                return
            }
            fileURL = loaded
            if let loaded {
                onLoaded(loaded)
                #if canImport(UIKit)
                viewerImage = await ImagePipeline.decode(fileURL: loaded, maxPixel: ImagePipeline.Size.viewer)
                loadFailed = viewerImage == nil
                #endif
            } else {
                loadFailed = true
            }
            isLoading = false
        }
    }

    private var errorView: some View {
        ContentUnavailableView {
            Label(String(localized: "Couldn't load photo", bundle: .module), systemImage: "exclamationmark.triangle")
                .foregroundStyle(HaloColor.mediaOverlayForeground)
        } description: {
            Text("Check your connection and try again.", bundle: .module)
                .foregroundStyle(HaloColor.mediaOverlayForeground.opacity(0.8))
        } actions: {
            Button(String(localized: "Try again", bundle: .module)) {
                reloadToken += 1
            }
            .buttonStyle(.haloPrimary(.compact))
        }
        .padding(HaloSpacing.l)
        .contentShape(.rect)
        .onTapGesture(perform: onSingleTap)
    }

    private var fallbackView: some View {
        VStack(spacing: HaloSpacing.m) {
            Image(systemName: item.fallbackSymbol)
                .font(.largeTitle)
                .foregroundStyle(HaloColor.mediaOverlayForeground.opacity(0.85))
            Text(item.title)
                .font(HaloTypography.headline)
                .foregroundStyle(HaloColor.mediaOverlayForeground)
                .multilineTextAlignment(.center)
                .padding(.horizontal, HaloSpacing.l)
        }
        .contentShape(.rect)
        .onTapGesture(perform: onSingleTap)
    }
}
#endif
