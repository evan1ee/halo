#if canImport(UIKit)
import HaloDesignSystem
import CoreLocation
import HaloDomain
import MapKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The panel under the composer: the expression panel (Emoji · Express · GIF · Sticker) or attachments
/// (docs/features/COMPOSER_PANELS.md §4–§7). Panels never touch the composer: they insert or send through the view model.
struct ComposerPanelContent: View {
    let panel: ComposerPanel
    let model: TimelineViewModel
    let input: ComposerInputController
    let gifPanel: (@MainActor () -> AnyView)?
    let stickerPanel: (@MainActor () -> AnyView)?
    let lifeShare: LifeSharePanel?
    let cardDesigner: CardDesignerPanel?
    @Binding var choosingFile: Bool

    var body: some View {
        switch panel {
        case .expression:
            ExpressionPanel(model: model, input: input, gifPanel: gifPanel, stickerPanel: stickerPanel)
        case .attachments:
            AttachmentPanel(model: model, input: input, lifeShare: lifeShare, cardDesigner: cardDesigner, choosingFile: $choosingFile)
        }
    }
}

// MARK: - Expression panel

/// Emoji, effects, GIFs and stickers behind one floating tab pill; the last tab is remembered, as in the system keyboard.
struct ExpressionPanel: View {
    enum Tab: String, Hashable, Identifiable {
        case gifs, stickers, emoji, express
        var id: String { rawValue }
    }

    let model: TimelineViewModel
    let input: ComposerInputController
    let gifPanel: (@MainActor () -> AnyView)?
    let stickerPanel: (@MainActor () -> AnyView)?
    /// Opens on Emoji the first time, then on the last tab used (a new key, so earlier builds' choice doesn't carry over).
    @AppStorage("halo.composer.expressionTab.v2") private var stored = Tab.emoji.rawValue

    /// Emoji · Express · GIFs · Stickers (founder, 2026-11-23; Express moved here from the attachment panel, D168).
    private var tabs: [Tab] {
        var tabs: [Tab] = [.emoji, .express]
        if gifPanel != nil { tabs.append(.gifs) }
        if stickerPanel != nil { tabs.append(.stickers) }
        return tabs
    }

    private var tab: Binding<Tab> {
        Binding(
            get: { Tab(rawValue: stored).flatMap { tabs.contains($0) ? $0 : nil } ?? tabs.first ?? .emoji },
            set: { stored = $0.rawValue }
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab.wrappedValue {
                case .gifs: gifPanel?()
                case .stickers: stickerPanel?()
                case .emoji: EmojiPanel(model: model)
                case .express: ExpressTab(model: model, input: input)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // Grids scroll on under the home indicator, behind the pill, instead of stopping above a blank strip (D175);
            // scroll views add the inset to their content, so the last row still clears the pill.
            .ignoresSafeArea(.container, edges: .bottom)

            // The pill hides while a panel's search field has the keyboard up.
            if tabs.count > 1, !input.state.panelSearching {
                // Icons alone (founder, D167) in a compact pill, always centred; the delete key sits at the trailing edge on
                // Emoji only (D172).
                PanelTabPill(
                    items: tabs.map { tab in
                        switch tab {
                        case .gifs: .init(tab: tab, title: "GIF", systemImage: "film", identifier: "panel-tab-gifs")
                        case .stickers: .init(tab: tab, title: String(localized: "Sticker", bundle: .module), glyph: .sticker,
                                              identifier: "panel-tab-stickers")
                        case .emoji: .init(tab: tab, title: String(localized: "Emoji", bundle: .module), systemImage: "face.smiling",
                                           identifier: "panel-tab-emoji")
                        case .express: .init(tab: tab, title: String(localized: "Express", bundle: .module), systemImage: "sparkles",
                                             identifier: "panel-tab-express")
                        }
                    },
                    selection: tab,
                    stacked: true,
                    showsTitles: false
                )
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    if tab.wrappedValue == .emoji {
                        ComposerCircleButton(systemImage: "delete.left", label: String(localized: "Delete", bundle: .module)) { model.deleteBackward() }
                            .padding(.trailing, HaloSpacing.m)
                            .accessibilityIdentifier("emoji-delete")
                    }
                }
                .padding(.bottom, HaloSpacing.s)
                .transition(.opacity)
            }
        }
    }
}

// MARK: - Emoji panel

/// The full emoji set (`EmojiKeyboard`): recently used first, and a search bar holding the category filters (D166). A filter
/// shows that category alone, as Express's shelves do; tapping it again shows everything. Tapping an emoji inserts it at the end
/// of the draft and keeps the panel open.
struct EmojiPanel: View {
    /// A category filter: recently used, or one of the keyboard's sections.
    enum Filter: Hashable {
        case recent
        case section(EmojiKeyboard.Section)
    }

    let model: TimelineViewModel
    @State private var search = ""
    @State private var filter: Filter?

    private let columns = [GridItem(.adaptive(minimum: 42), spacing: HaloSpacing.xs)]

    private static func symbol(_ section: EmojiKeyboard.Section) -> String {
        switch section {
        case .smileys: "face.smiling"
        case .nature: "leaf"
        case .food: "fork.knife"
        case .activity: "soccerball"
        case .travel: "car"
        case .objects: "lightbulb"
        case .symbols: "heart"
        case .flags: "flag"
        }
    }

    /// The filter on show: the chosen one while it exists (Recently used is empty until an emoji is used).
    private var current: Filter? { filter == .recent && model.recentEmoji.isEmpty ? nil : filter }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: HaloSpacing.xs) {
                PanelSearchField(text: $search, placeholder: String(localized: "Search emoji", bundle: .module), identifier: "emoji-search") {
                    categoryFilters
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.top, HaloSpacing.s)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: HaloSpacing.s) {
                        if search.trimmingCharacters(in: .whitespaces).isEmpty {
                            switch current {
                            case .recent?:
                                section(String(localized: "Recently used", bundle: .module), model.recentEmoji)
                            case .section(let only)?:
                                section(only.title, EmojiKeyboard.emoji(in: only))
                            case nil:
                                if !model.recentEmoji.isEmpty {
                                    section(String(localized: "Recently used", bundle: .module), model.recentEmoji)
                                }
                                ForEach(EmojiKeyboard.Section.allCases) { section in
                                    self.section(section.title, EmojiKeyboard.emoji(in: section))
                                }
                            }
                        } else {
                            let hits = EmojiKeyboard.search(search)
                            if hits.isEmpty {
                                Text("No emoji found", bundle: .module).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                                    .frame(maxWidth: .infinity).padding(.top, HaloSpacing.l)
                            } else {
                                grid(hits)
                            }
                        }
                    }
                    .padding(.horizontal, HaloSpacing.m)
                    .padding(.bottom, ComposerPanelMetrics.tabPillClearance)
                    .id("emoji-top")
                }
                .scrollDismissesKeyboard(.immediately)
                .onChange(of: current) { proxy.scrollTo("emoji-top", anchor: .top) }
            }
        }
    }

    /// The category filters, inside the search bar and scrolling sideways (founder, D166): one at a time, as in Express.
    @ViewBuilder private var categoryFilters: some View {
        if !model.recentEmoji.isEmpty {
            filterChip(.recent, title: String(localized: "Recently used", bundle: .module), symbol: "clock", identifier: "emoji-category-recent")
        }
        ForEach(EmojiKeyboard.Section.allCases) { section in
            filterChip(.section(section), title: section.title, symbol: Self.symbol(section), identifier: "emoji-category-\(section.id)")
        }
    }

    private func filterChip(_ item: Filter, title: String, symbol: String, identifier: String) -> some View {
        let selected = item == current
        return PanelSearchFilter(title, systemImage: symbol, selected: selected, identifier: identifier) {
            filter = selected ? nil : item
            search = ""
        }
    }

    private func section(_ title: String, _ emoji: [String]) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            Text(title.uppercased())
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textSecondary)
                .padding(.top, HaloSpacing.s)
                .accessibilityAddTraits(.isHeader)
            grid(emoji)
        }
    }

    private func grid(_ emoji: [String]) -> some View {
        LazyVGrid(columns: columns, spacing: HaloSpacing.xs) {
            ForEach(emoji, id: \.self) { item in
                Button { model.insertEmoji(item) } label: {
                    Text(item)
                        .font(HaloTypography.title)
                        .frame(minWidth: 42, minHeight: 42)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(EmojiKeyboard.name(of: item) ?? item)
            }
        }
    }
}

// MARK: - Attachment panel

/// Telegram's attach sheet as a panel (COMPOSER_PANELS §7, D100, D154, D163, D168): Gallery · File · Share · Article · More
/// behind a floating pill of icons. Share holds location and LifeShare; effects moved to the expression panel's Express tab
/// (D168); polls live in More alongside the other interactive messages.
/// It always opens on Gallery.
struct AttachmentPanel: View {
    enum Tab: String, Hashable, Identifiable {
        case gallery, file, share, article, more
        var id: String { rawValue }
    }

    let model: TimelineViewModel
    let input: ComposerInputController
    let lifeShare: LifeSharePanel?
    let cardDesigner: CardDesignerPanel?
    @Binding var choosingFile: Bool
    @State private var tab = Tab.gallery

    var body: some View {
        // Sized by the panel, never by the tab: a tab taller than the panel used to grow the stack and push the pill down.
        GeometryReader { proxy in
            stack.frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var stack: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                // Only the scrolling grids reach under the home indicator (D175); fixed layouts (File, Share's location
                // buttons, Article) keep the safe area, or the pill would cover their bottom buttons.
                case .gallery: GalleryTab(model: model).ignoresSafeArea(.container, edges: .bottom)
                case .file: FileTab(model: model, choosingFile: $choosingFile)
                case .share: ShareTab(model: model, input: input, lifeShare: lifeShare)
                case .article: ArticleTab(model: model, input: input)
                case .more: MoreTab(model: model, input: input, cardDesigner: cardDesigner).ignoresSafeArea(.container, edges: .bottom)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if !input.state.panelSearching {
                PanelTabPill(
                    items: [
                        .init(tab: .gallery, title: String(localized: "Gallery", bundle: .module), systemImage: "photo.on.rectangle", identifier: "attach-tab-gallery"),
                        .init(tab: .file, title: String(localized: "File", bundle: .module), systemImage: "doc", identifier: "attach-tab-file"),
                        .init(tab: .share, title: String(localized: "Share", bundle: .module), systemImage: "square.and.arrow.up", identifier: "attach-tab-share"),
                        .init(tab: .article, title: String(localized: "Article", bundle: .module), systemImage: "doc.richtext", identifier: "attach-tab-article"),
                        .init(tab: .more, title: String(localized: "More", bundle: .module), systemImage: "square.grid.2x2", identifier: "attach-tab-more"),
                    ],
                    selection: $tab,
                    stacked: true,
                    showsTitles: false  // icons alone (founder, D168)
                )
                .padding(.bottom, HaloSpacing.s)
                .transition(.opacity)
            }
        }
    }
}

/// Streams a picked Photos video straight to a temporary disk file without loading it into memory (M19-5, M20-3).
private struct PickedVideoFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("halo-picked-video-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dest = dir.appendingPathComponent(received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: dest)
            return Self(url: dest)
        }
    }
}

/// The Gallery tab: Halo's own grid of the photo library, five to a row, with the camera as its first square (founder
/// 2026-12-03; M20-5 used the system's inline picker, which can't take a cell of ours). Read access is asked when the tab first
/// opens; with limited access the last square changes the selection; without access the camera stays and the system picker
/// (which needs no access) opens as a sheet. Checked or captured photos and videos join the composer's pending strip (M20-3).
private struct GalleryTab: View {
    private struct AttachedItem: Equatable {
        let id: String
        let isVideo: Bool
    }

    let model: TimelineViewModel
    /// The system picker's selection (the sheet offered without library access).
    @State private var selection: [PhotosPickerItem] = []
    /// Library items checked in the grid, in order.
    @State private var checked: [String] = []
    @State private var items: [PhotoLibraryItem] = []
    @State private var access: PhotoLibraryAccess?
    @State private var showsSystemPicker = false
    /// Item identifiers in the order their items were attached, to mirror unchecking.
    @State private var attached: [AttachedItem] = []
    @State private var camera = CameraPermissionController()
    @Environment(\.openURL) private var openURL
    @Environment(\.photoLibrary) private var library

    static let columns = 5
    static let gap: CGFloat = 2

    private var remaining: Int {
        let totalPending = model.pendingPhotos.count + model.pendingVideos.count
        return max(1, TimelineViewModel.maxPendingPhotos - totalPending + attached.count)
    }

    var body: some View {
        Group {
            if model.canSendImages || model.canSendVideos {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: Self.columns), spacing: Self.gap) {
                        CameraTile(allowsVideo: model.canSendVideos, isLoading: camera.isRequestingPermission) {
                            Task { await camera.openCamera() }
                        }
                        .aspectRatio(1, contentMode: .fit)
                        if access?.canBrowse == true {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                LibraryCell(item: item, number: checked.firstIndex(of: item.id).map { $0 + 1 }, index: index) { toggle(item) }
                            }
                            if access == .limited {
                                GalleryActionTile(symbol: "plus", title: String(localized: "More photos", bundle: .module), identifier: "library-manage") {
                                    library.manageLimitedSelection()
                                }
                            }
                        } else if access == .denied || access == .unavailable {
                            GalleryActionTile(symbol: "photo.on.rectangle", title: String(localized: "All photos", bundle: .module), identifier: "library-system-picker") {
                                showsSystemPicker = true
                            }
                        }
                    }
                    if access == .denied {
                        VStack(spacing: HaloSpacing.s) {
                            Text("Allow access to your photos to see them here.", bundle: .module)
                                .font(HaloTypography.meta)
                                .foregroundStyle(HaloColor.textSecondary)
                                .multilineTextAlignment(.center)
                            if let settings = URL(string: UIApplication.openSettingsURLString) {
                                Button(String(localized: "Open Settings", bundle: .module)) { openURL(settings) }
                                    .buttonStyle(PanelPromptButtonStyle(prominent: false))
                                    .accessibilityIdentifier("library-open-settings")
                            }
                        }
                        .padding(HaloSpacing.l)
                    }
                }
                .scrollIndicators(.hidden)
                // Inset from the panel's rounded top corners, which would otherwise round the first square; the bottom clears the pill.
                .contentMargins(.top, HaloSpacing.m, for: .scrollContent)
                .contentMargins(.horizontal, HaloSpacing.xs, for: .scrollContent)
                .contentMargins(.bottom, ComposerPanelMetrics.tabPillClearance, for: .scrollContent)
                .accessibilityIdentifier("photo-grid")
                .task { await loadLibrary() }
                .task {
                    for await _ in library.changes() { await reload() }
                }
            } else {
                ContentUnavailableView(String(localized: "Media can't be sent here", bundle: .module), systemImage: "photo.badge.exclamationmark")
            }
        }
        .photosPicker(
            isPresented: $showsSystemPicker, selection: $selection, maxSelectionCount: remaining, selectionBehavior: .ordered,
            matching: model.canSendVideos ? .any(of: [.images, .videos]) : .images, preferredItemEncoding: .current)
        .fullScreenCover(isPresented: Binding(
            get: { camera.isPresentingCamera },
            set: { if !$0 { camera.dismissCamera() } }
        )) {
            CameraPickerSheet(
                allowsVideo: model.canSendVideos,
                onCapture: { result in
                    camera.dismissCamera()
                    Task { await handleCapture(result) }
                },
                onError: { message in
                    camera.reportCaptureError(message)
                },
                onCancel: {
                    camera.dismissCamera()
                }
            )
            .ignoresSafeArea()
        }
        .sheet(item: Binding(
            get: { camera.statusSheet },
            set: { if $0 == nil { camera.dismissStatusSheet() } }
        )) { status in
            ScrollView {
                CameraStatusSheet(
                    status: status,
                    onOpenSettings: URL(string: UIApplication.openSettingsURLString).map { url in
                        { openURL(url) }
                    },
                    onDismiss: { camera.dismissStatusSheet() }
                )
            }
            .scrollBounceBehavior(.basedOnSize)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .onChange(of: selection) { _, new in Task { await sync(to: new) } }
        .onChange(of: model.pendingPhotos.count + model.pendingVideos.count) { _, count in
            // Sent, or an item removed from the strip: the picker's checkmarks can no longer be matched, so they reset.
            if count < attached.count {
                attached = []
                selection = []
                checked = []
            }
        }
    }

    private func loadLibrary() async {
        var current = library.access()
        if current == .notDetermined { current = await library.requestAccess() }
        access = current
        await reload()
    }

    private func reload() async {
        let current = library.access()
        access = current
        guard current.canBrowse else { items = []; return }
        items = await library.recent(600, model.canSendVideos)
        checked.removeAll { id in !items.contains { $0.id == id } }
    }

    private func toggle(_ item: PhotoLibraryItem) {
        if let index = checked.firstIndex(of: item.id) {
            checked.remove(at: index)
        } else {
            guard checked.count < remaining else { return }
            checked.append(item.id)
        }
        let order = checked
        Task { await syncLibrary(to: order) }
    }

    /// Mirrors the grid's checks into pending photos and videos, as `sync(to:)` does for the system picker.
    private func syncLibrary(to new: [String]) async {
        removeUnchecked(keeping: Set(new))
        for id in new where !attached.contains(where: { $0.id == id }) {
            guard checked.contains(id) else { continue }  // unchecked again while an earlier item loaded
            switch await library.load(id) {
            case .photo(let data, let filename)?:
                let before = model.pendingPhotos.count
                await model.attachPhoto(data: data, filename: filename)
                if model.pendingPhotos.count > before { attached.append(AttachedItem(id: id, isVideo: false)) }
            case .video(let fileURL, let filename, let mimeType)?:
                defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }  // best-effort: temporary copy
                let before = model.pendingVideos.count
                await model.attachVideo(fileURL: fileURL, filename: filename, mimeType: mimeType)
                if model.pendingVideos.count > before { attached.append(AttachedItem(id: id, isVideo: true)) }
            case nil:
                checked.removeAll { $0 == id }  // couldn't be read (an iCloud original offline): not shown as checked
            }
        }
    }

    /// Removes attached items whose identifiers aren't in `ids` from the end of their pending strips.
    private func removeUnchecked(keeping ids: Set<String>) {
        let attachedPhotos = attached.filter { !$0.isVideo }
        let photoBase = max(0, model.pendingPhotos.count - attachedPhotos.count)
        for (offset, entry) in attachedPhotos.enumerated().reversed() where !ids.contains(entry.id) {
            model.removePendingPhoto(at: photoBase + offset)
        }
        let attachedVideos = attached.filter(\.isVideo)
        let videoBase = max(0, model.pendingVideos.count - attachedVideos.count)
        for (offset, entry) in attachedVideos.enumerated().reversed() where !ids.contains(entry.id) {
            model.removePendingVideo(at: videoBase + offset)
        }
        attached.removeAll { !ids.contains($0.id) }
    }

    private func handleCapture(_ result: CameraCaptureResult) async {
        switch result {
        case .photo(let data, let filename):
            await model.attachPhoto(data: data, filename: filename)
        case .video(let fileURL, let filename, let mimeType):
            defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
            await model.attachVideo(fileURL: fileURL, filename: filename, mimeType: mimeType)
        }
    }

    /// Mirrors the picker's selection into pending photos and videos: newly checked items are prepared and attached
    /// in order, unchecked ones are removed again.
    private func sync(to new: [PhotosPickerItem]) async {
        let newIDs = Set(new.enumerated().map { index, item in item.itemIdentifier ?? "item-\(index)" })
        removeUnchecked(keeping: newIDs)

        for (index, item) in new.enumerated() {
            let id = item.itemIdentifier ?? "item-\(index)"
            guard !attached.contains(where: { $0.id == id }) else { continue }
            let isVideo = model.canSendVideos && item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) })
            if isVideo {
                guard let picked = try? await item.loadTransferable(type: PickedVideoFile.self) else { continue }  // best-effort: an unreadable picker item is skipped
                defer { try? FileManager.default.removeItem(at: picked.url.deletingLastPathComponent()) }
                let ext = picked.url.pathExtension
                let mime = UTType(filenameExtension: ext)?.preferredMIMEType ?? "video/mp4"
                let before = model.pendingVideos.count
                await model.attachVideo(fileURL: picked.url, filename: picked.url.lastPathComponent, mimeType: mime)
                if model.pendingVideos.count > before { attached.append(AttachedItem(id: id, isVideo: true)) }
            } else {
                guard let data = try? await item.loadTransferable(type: Data.self) else { continue }  // best-effort: an item the picker can't read is skipped
                let before = model.pendingPhotos.count
                await model.attachPhoto(data: data, filename: id.components(separatedBy: "/").first ?? "photo")
                if model.pendingPhotos.count > before { attached.append(AttachedItem(id: id, isVideo: false)) }
            }
        }
    }
}

/// A fixed panel tab's invitation (File, Article): an icon, a line, a sentence and compact capsule buttons, centred in the
/// room above the tab pill. Two buttons sit side by side when they fit, else stacked; a panel too short for it all scrolls.
struct PanelPrompt<Actions: View>: View {
    let symbol: String
    let title: String
    let detail: String
    @ViewBuilder let actions: Actions
    @ScaledMetric(relativeTo: .title) private var badge: CGFloat = 52

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: HaloSpacing.s) {
                    Image(systemName: symbol)
                        .font(HaloTypography.title)
                        .foregroundStyle(HaloColor.accent)
                        .frame(width: badge, height: badge)
                        .background(HaloColor.accent.opacity(0.12), in: Circle())
                        .accessibilityHidden(true)
                    Text(title)
                        .font(HaloTypography.headline)
                        .foregroundStyle(HaloColor.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.top, HaloSpacing.xs)
                    Text(detail)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 300)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: HaloSpacing.s) { actions }
                        VStack(spacing: HaloSpacing.s) { actions }
                    }
                    .padding(.top, HaloSpacing.s)
                }
                .padding(.horizontal, HaloSpacing.l)
                .padding(.top, HaloSpacing.m)
                .padding(.bottom, ComposerPanelMetrics.tabPillClearance)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// A compact capsule sized to its label: filled for the main action, tinted for the other.
struct PanelPromptButtonStyle: ButtonStyle {
    let prominent: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(HaloTypography.bodyEmphasis)
            .lineLimit(1)
            .foregroundStyle(prominent ? HaloColor.onAccent : HaloColor.accent)
            .padding(.horizontal, HaloSpacing.l)
            .padding(.vertical, HaloSpacing.s)
            .frame(minHeight: 44)
            .background(prominent ? HaloColor.accent : HaloColor.accent.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// Any file from Files, sent as is (up to 50 MB). An image on the clipboard is pasted into the message field instead.
private struct FileTab: View {
    let model: TimelineViewModel
    @Binding var choosingFile: Bool

    var body: some View {
        PanelPrompt(
            symbol: "doc.badge.plus",
            title: String(localized: "Send a file as it is", bundle: .module),
            detail: String(localized: "Documents, audio, video or anything else up to 50 MB.", bundle: .module)
        ) {
            Button { choosingFile = true } label: {
                Label(String(localized: "Choose from Files", bundle: .module), systemImage: "folder")
            }
            .buttonStyle(PanelPromptButtonStyle(prominent: true))
            .disabled(model.isSendingFile)
            .accessibilityIdentifier("file-button")
        }
    }
}

/// A map to send the current location or a pin dropped at the map's centre (D100). Location access is asked for only
/// when this tab opens; without it the pin still works.
/// Halo's location sharing (D100): the current position or a pinned place as `m.location`; the Share tab's Location item (D163).
struct LocationTab: View {
    let model: TimelineViewModel
    let input: ComposerInputController
    @State private var position = MapCameraPosition.userLocation(fallback: .automatic)
    @State private var center: CLLocationCoordinate2D?
    @State private var current: CLLocation?
    @State private var access = CLAuthorizationStatus.notDetermined
    @State private var sending = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Map(position: $position) { UserAnnotation() }
                    .mapControls { MapUserLocationButton() }
                    .onMapCameraChange(frequency: .onEnd) { center = $0.region.center }
                Image(systemName: "mappin")
                    .font(HaloTypography.title)
                    .foregroundStyle(HaloColor.danger)
                    .offset(y: -12)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .clipShape(.rect(cornerRadius: HaloRadius.medium, style: .continuous))
            .padding(.horizontal, HaloSpacing.s)
            .padding(.top, HaloSpacing.s)
            VStack(spacing: HaloSpacing.xs) {
                // Both in one row with short titles, so the map gets the room (founder, D170); stacked only when the text is
                // too large for one row. The current-location button is always offered (D165).
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: HaloSpacing.s) { currentLocationButton; pinnedPlaceButton }
                    VStack(spacing: HaloSpacing.s) { currentLocationButton; pinnedPlaceButton }
                }
                if access == .denied || access == .restricted {
                    Text("Location access is off for Halo.", bundle: .module)
                        .font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).multilineTextAlignment(.center)
                }
            }
            .disabled(sending)
            .padding(.horizontal, HaloSpacing.m)
            .padding(.top, HaloSpacing.s)
            .padding(.bottom, ComposerPanelMetrics.tabPillClearance)
        }
        .task {
            // Asks for "while using" access the first time this tab opens, then follows the position while it is shown.
            let session = CLServiceSession(authorization: .whenInUse)
            defer { session.invalidate() }
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if update.authorizationDenied || update.authorizationDeniedGlobally { access = .denied }
                    if let location = update.location {
                        access = .authorizedWhenInUse
                        current = location
                        if center == nil { center = location.coordinate }
                    }
                }
            } catch {}
        }
    }

    private var pinnedPlaceButton: some View {
        Button { if let center { send(OutgoingLocation(latitude: center.latitude, longitude: center.longitude, isOwnLocation: false)) } } label: {
            Label(String(localized: "Pinned place", bundle: .module), systemImage: "mappin").lineLimit(1).frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.regular)
        .disabled(center == nil)
        .accessibilityLabel(Text("Send the pinned place", bundle: .module))
        .accessibilityIdentifier("send-pinned-location")
    }

    @ViewBuilder private var currentLocationButton: some View {
        if access == .denied || access == .restricted {
            Button { if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) } } label: {
                Label(String(localized: "Allow access", bundle: .module), systemImage: "location.slash").lineLimit(1).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .accessibilityLabel(Text("Allow location access", bundle: .module))
            .accessibilityIdentifier("send-current-location")
        } else {
            Button {
                if let current {
                    send(OutgoingLocation(latitude: current.coordinate.latitude, longitude: current.coordinate.longitude,
                                          accuracy: current.horizontalAccuracy, isOwnLocation: true))
                }
            } label: {
                HStack(spacing: HaloSpacing.xs) {
                    if current == nil {
                        ProgressView().controlSize(.small)
                        Text("Locating…", bundle: .module)
                    } else {
                        Label(String(localized: "My location", bundle: .module), systemImage: "location.fill")
                    }
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .disabled(current == nil)
            .accessibilityLabel(current == nil ? Text("Finding your location…", bundle: .module) : Text("Send my current location", bundle: .module))
            .accessibilityIdentifier("send-current-location")
        }
    }

    private func send(_ location: OutgoingLocation) {
        sending = true
        Task {
            if await model.sendLocation(location) { input.dismiss() }
            sending = false
        }
    }
}

/// The poll form (D100, D154): question, 2–20 answers, multiple choice, hidden results (opened from More).
struct PollComposer: View {
    let model: TimelineViewModel
    let onSent: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var question = ""
    @State private var answers = ["", ""]
    @State private var multiple = false
    @State private var hidden = false
    @State private var sending = false
    @FocusState private var focusedAnswer: Int?

    private var poll: OutgoingPoll {
        OutgoingPoll(question: question, answers: answers, allowsMultipleAnswers: multiple, hidesResultsUntilEnd: hidden)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "Question", bundle: .module)) {
                    TextField(String(localized: "Ask a question", bundle: .module), text: $question, axis: .vertical)
                        .lineLimit(1...4)
                        .accessibilityIdentifier("poll-question")
                }
                Section {
                    ForEach(answers.indices, id: \.self) { index in
                        TextField(String(localized: "Answer \(index + 1)", bundle: .module), text: $answers[index])
                            .focused($focusedAnswer, equals: index)
                            .submitLabel(index == answers.count - 1 ? .done : .next)
                            .onSubmit { focusedAnswer = index + 1 < answers.count ? index + 1 : nil }
                            .accessibilityIdentifier("poll-answer-\(index)")
                    }
                    .onDelete { offsets in
                        guard answers.count - offsets.count >= 2 else { return }
                        answers.remove(atOffsets: offsets)
                    }
                    if answers.count < OutgoingPoll.maximumAnswers {
                        Button(String(localized: "Add an answer", bundle: .module), systemImage: "plus.circle.fill") {
                            answers.append("")
                            focusedAnswer = answers.count - 1
                        }
                        .accessibilityIdentifier("poll-add-answer")
                    }
                } header: {
                    Text("Answers", bundle: .module)
                } footer: {
                    Text("At least two. Swipe to remove one.", bundle: .module)
                }
                if let error = model.sendError, !sending {
                    Section { Text(error).foregroundStyle(HaloColor.danger) }
                }
                Section {
                    Toggle(String(localized: "Multiple answers", bundle: .module), isOn: $multiple)
                    Toggle(String(localized: "Hide results until the poll ends", bundle: .module), isOn: $hidden)
                }
            }
            .navigationTitle(String(localized: "New poll", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Send", bundle: .module)) {
                        sending = true
                        Task {
                            if await model.createPoll(poll) {
                                dismiss()
                                onSent()
                            }
                            sending = false
                        }
                    }
                    .disabled(!poll.isValid || sending)
                    .accessibilityIdentifier("poll-send")
                }
            }
        }
    }
}
#endif
