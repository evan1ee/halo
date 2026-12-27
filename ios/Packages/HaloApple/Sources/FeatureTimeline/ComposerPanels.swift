#if canImport(UIKit)
import HaloDesignSystem
import CoreLocation
import HaloDomain
import MapKit
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The panel under the composer: the expression panel (Emoji · Express · GIF · Sticker) or attachments.
/// Panels never touch the composer: they insert or send through the view model.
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
    /// The Express "+" was tapped: Express opens its creation sheet and clears this.
    @State private var createEffectRequested = false
    /// The sticker panel's "+": its label while the panel offers one, and whether it was tapped.
    @State private var createPackLabel: String?
    @State private var createPackRequested = false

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
                case .stickers: stickerPanel?().environment(\.panelCreateRequested, $createPackRequested)
                case .emoji: EmojiPanel(model: model)
                case .express: ExpressTab(model: model, input: input, createRequested: $createEffectRequested)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // Grids scroll on under the home indicator, behind the pill, instead of stopping above a blank strip;
            // scroll views add the inset to their content, so the last row still clears the pill.
            .ignoresSafeArea(.container, edges: .bottom)
            .onPreferenceChange(PanelCreateActionKey.self) { createPackLabel = $0 }

            // The pill hides while a panel's search field has the keyboard up.
            if tabs.count > 1, !input.state.panelSearching {
                // Icons alone in a compact pill, always centred; the delete key sits at the trailing edge on
                // Emoji only.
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
                        ComposerCircleButton(systemImage: "delete.left", label: String(localized: "Delete", bundle: .module)) { model.composer.deleteBackward() }
                            .padding(.trailing, HaloSpacing.m)
                            .accessibilityIdentifier("emoji-delete")
                    } else if tab.wrappedValue == .express, model.interactive.customEffects != nil {
                        // Express's own key in the delete key's place: make a Halo Emoji of your own.
                        ComposerCircleButton(systemImage: "plus", label: String(localized: "Create Halo Emoji", bundle: .module)) {
                            createEffectRequested = true
                        }
                        .padding(.trailing, HaloSpacing.m)
                        .accessibilityIdentifier("express-create")
                    } else if tab.wrappedValue == .stickers, let createPackLabel {
                        ComposerCircleButton(systemImage: "plus", label: createPackLabel) { createPackRequested = true }
                            .padding(.trailing, HaloSpacing.m)
                            .accessibilityIdentifier("new-pack")
                    }
                }
                .padding(.bottom, HaloSpacing.s)
                .transition(.opacity)
            }
        }
    }
}

// MARK: - Emoji panel

/// The full emoji set (`EmojiKeyboard`): recently used first, and a search bar holding the category filters. A filter
/// shows that category alone, as Express's shelves do; tapping it again shows everything. Tapping an emoji inserts it at the end
/// of the draft and keeps the panel open.
struct EmojiPanel: View {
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
    private var current: Filter? { filter == .recent && model.composer.recentEmoji.isEmpty ? nil : filter }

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
                                section(String(localized: "Recently used", bundle: .module), model.composer.recentEmoji)
                            case .section(let only)?:
                                section(only.title, EmojiKeyboard.emoji(in: only))
                            case nil:
                                if !model.composer.recentEmoji.isEmpty {
                                    section(String(localized: "Recently used", bundle: .module), model.composer.recentEmoji)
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

    /// The category filters, inside the search bar and scrolling sideways: one at a time, as in Express.
    @ViewBuilder private var categoryFilters: some View {
        if !model.composer.recentEmoji.isEmpty {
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
                Button { model.composer.insertEmoji(item) } label: {
                    Text(item)
                        .font(HaloTypography.title)
                        .frame(minWidth: 42, minHeight: 42)
                        .contentShape(.rect)
                }
                .buttonStyle(.haloPress)
                .accessibilityLabel(EmojiKeyboard.name(of: item) ?? item)
            }
        }
    }
}

// MARK: - Attachment panel

/// Telegram's attach sheet as a panel: Gallery · File · Location · Daylog · More behind a floating pill of named tabs.
/// Effects live in the expression panel's Express tab; articles and polls live in More with the interactive messages.
/// It always opens on Gallery.
struct AttachmentPanel: View {
    enum Tab: String, Hashable, Identifiable {
        case gallery, file, location, daylog, more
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
                // Only the scrolling grids reach under the home indicator; fixed layouts (File, Location's
                // buttons) keep the safe area, or the pill would cover their bottom buttons.
                case .gallery: GalleryTab(model: model).ignoresSafeArea(.container, edges: .bottom)
                case .file: FileTab(model: model, choosingFile: $choosingFile)
                case .location: LocationTab(model: model, input: input)
                case .daylog: if let lifeShare { DaylogTab(input: input, lifeShare: lifeShare) }
                case .more: MoreTab(model: model, input: input, cardDesigner: cardDesigner).ignoresSafeArea(.container, edges: .bottom)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if !input.state.panelSearching {
                PanelTabPill(
                    items: items,
                    selection: $tab,
                    stacked: true
                )
                .padding(.bottom, HaloSpacing.s)
                .transition(.opacity)
            }
        }
    }

    private var items: [PanelTabPill<Tab>.Item] {
        var items: [PanelTabPill<Tab>.Item] = [
            .init(tab: .gallery, title: String(localized: "Gallery", bundle: .module), systemImage: "photo.on.rectangle", identifier: "attach-tab-gallery"),
            .init(tab: .file, title: String(localized: "File", bundle: .module), systemImage: "doc", identifier: "attach-tab-file"),
            .init(tab: .location, title: String(localized: "Location", bundle: .module), systemImage: "mappin.and.ellipse", identifier: "attach-tab-location"),
        ]
        if lifeShare != nil {
            items.append(.init(tab: .daylog, title: String(localized: "Daylog", bundle: .module), systemImage: "heart.text.square", identifier: "attach-tab-daylog"))
        }
        items.append(.init(tab: .more, title: String(localized: "More", bundle: .module), systemImage: "square.grid.2x2", identifier: "attach-tab-more"))
        return items
    }
}

/// Streams a picked Photos video straight to a temporary disk file without loading it into memory.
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

/// The Gallery tab: Halo's own grid of the photo library, five to a row, with the camera as its first square
/// (the system's inline picker can't take a custom cell). Read access is asked when the tab first
/// opens; with limited access the last square changes the selection; without access the camera stays and the system picker
/// (which needs no access) opens as a sheet. Checked or captured photos and videos join the composer's pending strip.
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
        let totalPending = model.composer.pendingPhotos.count + model.composer.pendingVideos.count
        return max(1, TimelineComposerModel.maxPendingPhotos - totalPending + attached.count)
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
                                    .buttonStyle(.haloSecondary)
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
        .onChange(of: model.composer.pendingPhotos.count + model.composer.pendingVideos.count) { _, count in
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
                let before = model.composer.pendingPhotos.count
                await model.attachPhoto(data: data, filename: filename)
                if model.composer.pendingPhotos.count > before { attached.append(AttachedItem(id: id, isVideo: false)) }
            case .video(let fileURL, let filename, let mimeType)?:
                defer { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }  // best-effort: temporary copy
                let before = model.composer.pendingVideos.count
                await model.attachVideo(fileURL: fileURL, filename: filename, mimeType: mimeType)
                if model.composer.pendingVideos.count > before { attached.append(AttachedItem(id: id, isVideo: true)) }
            case nil:
                checked.removeAll { $0 == id }  // couldn't be read (an iCloud original offline): not shown as checked
            }
        }
    }

    /// Removes attached items whose identifiers aren't in `ids` from the end of their pending strips.
    private func removeUnchecked(keeping ids: Set<String>) {
        let attachedPhotos = attached.filter { !$0.isVideo }
        let photoBase = max(0, model.composer.pendingPhotos.count - attachedPhotos.count)
        for (offset, entry) in attachedPhotos.enumerated().reversed() where !ids.contains(entry.id) {
            model.composer.removePendingPhoto(at: photoBase + offset)
        }
        let attachedVideos = attached.filter(\.isVideo)
        let videoBase = max(0, model.composer.pendingVideos.count - attachedVideos.count)
        for (offset, entry) in attachedVideos.enumerated().reversed() where !ids.contains(entry.id) {
            model.composer.removePendingVideo(at: videoBase + offset)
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
                let before = model.composer.pendingVideos.count
                await model.attachVideo(fileURL: picked.url, filename: picked.url.lastPathComponent, mimeType: mime)
                if model.composer.pendingVideos.count > before { attached.append(AttachedItem(id: id, isVideo: true)) }
            } else {
                guard let data = try? await item.loadTransferable(type: Data.self) else { continue }  // best-effort: an item the picker can't read is skipped
                let before = model.composer.pendingPhotos.count
                await model.attachPhoto(data: data, filename: id.components(separatedBy: "/").first ?? "photo")
                if model.composer.pendingPhotos.count > before { attached.append(AttachedItem(id: id, isVideo: false)) }
            }
        }
    }
}

/// A fixed panel tab's invitation (File, Article): a soft-tinted feature squircle, a line, a sentence and glass capsule
/// buttons, centred in the room above the tab pill. Two buttons sit side by side when they fit, else stacked; a panel too
/// short for it all scrolls.
struct PanelPrompt<Actions: View>: View {
    let symbol: String
    let tone: FeatureIconTone
    let title: String
    let detail: String
    @ViewBuilder let actions: Actions

    init(
        symbol: String,
        tone: FeatureIconTone = .blue,
        title: String,
        detail: String,
        @ViewBuilder actions: () -> Actions
    ) {
        self.symbol = symbol
        self.tone = tone
        self.title = title
        self.detail = detail
        self.actions = actions()
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: HaloSpacing.s) {
                    FeatureIconBadge(systemName: symbol, tone: tone, size: 52)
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

/// Any file from Files, sent as is (up to 50 MB). An image on the clipboard is pasted into the message field instead.
private struct FileTab: View {
    let model: TimelineViewModel
    @Binding var choosingFile: Bool

    var body: some View {
        PanelPrompt(
            symbol: "doc.badge.plus",
            tone: .blue,
            title: String(localized: "Send a file as it is", bundle: .module),
            detail: String(localized: "Documents, audio, video or anything else up to 50 MB.", bundle: .module)
        ) {
            Button { choosingFile = true } label: {
                Label(String(localized: "Choose from Files", bundle: .module), systemImage: "folder")
            }
            .buttonStyle(.haloPrimary)
            .disabled(model.composer.isSendingFile)
            .accessibilityIdentifier("file-button")
        }
    }
}

/// A map to send the current location or a pinned place as `m.location`.
/// Location access is asked for only when this tab opens; without it the pin still works.
struct LocationTab: View {
    let model: TimelineViewModel
    let input: ComposerInputController
    @State private var position = MapCameraPosition.userLocation(fallback: .automatic)
    @State private var pin = PinnedPlaceModel(lookUp: Self.placeName)
    @State private var current: CLLocation?
    @State private var access = CLAuthorizationStatus.notDetermined
    @State private var sending = false
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                Map(position: $position) { UserAnnotation() }
                    .mapControls { MapUserLocationButton() }
                    .onMapCameraChange(frequency: .onEnd) { context in
                        let center = context.region.center
                        pin.mapRested(at: .init(latitude: center.latitude, longitude: center.longitude), byUser: position.positionedByUser)
                    }
                Image(systemName: "mappin")
                    .font(HaloTypography.title)
                    .foregroundStyle(HaloColor.danger)
                    .offset(y: -12)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(.container, edges: .bottom)

            VStack(spacing: HaloSpacing.xs) {
                if access == .denied || access == .restricted {
                    Text("Location access is off for Halo.", bundle: .module)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, HaloSpacing.s)
                        .padding(.vertical, HaloSpacing.xxs)
                        .haloGlass(.regular, in: .capsule)
                }
                // Side by side above the tab pill; stacked only at accessibility text sizes.
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: HaloSpacing.xs) { currentLocationButton; pinnedPlaceButton }
                } else {
                    HStack(spacing: HaloSpacing.s) { currentLocationButton; pinnedPlaceButton }
                }
                if access != .denied && access != .restricted {
                    liveLocationButton
                }
            }
            .disabled(sending)
            .padding(.horizontal, HaloSpacing.m)
            .padding(.bottom, ComposerPanelMetrics.tabPillClearance + HaloSpacing.xs)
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
                    }
                }
            } catch { /* best-effort: location stream ends on cancellation or denial */ }
        }
    }

    private var pinnedPlaceButton: some View {
        Button {
            if let place = pin.coordinate {
                send(OutgoingLocation(latitude: place.latitude, longitude: place.longitude, description: pin.name, isOwnLocation: false))
            }
        } label: {
            Label(pinTitle, systemImage: "mappin")
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloSecondary(.small))
        .haloGlass(.regular.interactive(), in: .capsule)
        .disabled(pin.coordinate == nil)
        .accessibilityLabel(pin.coordinate == nil ? String(localized: "Move the map to choose a place", bundle: .module) : pinTitle)
        .accessibilityIdentifier("send-pinned-location")
    }

    private var pinTitle: String {
        guard pin.coordinate != nil else { return String(localized: "Move the map", bundle: .module) }
        guard let name = pin.name else { return String(localized: "Send this place", bundle: .module) }
        return String(localized: "Send \(name)", bundle: .module)
    }

    /// What Apple Maps calls the place under the pin; `nil` when it has no name for it or can't be reached.
    @concurrent private static func placeName(_ place: PinnedPlaceModel.Coordinate) async -> String? {
        let location = CLLocation(latitude: place.latitude, longitude: place.longitude)
        guard let items = try? await MKReverseGeocodingRequest(location: location)?.mapItems else { return nil }  // best-effort: the button then says "Send this place"
        return items.first?.name
    }

    @ViewBuilder private var currentLocationButton: some View {
        if access == .denied || access == .restricted {
            Button { if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) } } label: {
                Label(String(localized: "Allow access", bundle: .module), systemImage: "location.slash")
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary(.small))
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
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.haloPrimary(.small))
            .disabled(current == nil)
            .accessibilityLabel(current == nil ? Text("Finding your location…", bundle: .module) : Text("Send my current location", bundle: .module))
            .accessibilityIdentifier("send-current-location")
        }
    }

    private var liveLocationButton: some View {
        Menu {
            ForEach(LiveLocationDuration.allCases) { duration in
                Button(liveDurationLabel(duration)) {
                    let initial = current.map {
                        OutgoingLocation(
                            latitude: $0.coordinate.latitude,
                            longitude: $0.coordinate.longitude,
                            accuracy: $0.horizontalAccuracy,
                            isOwnLocation: true
                        )
                    }
                    sending = true
                    Task {
                        if await model.startLiveLocation(duration: duration, initialLocation: initial) {
                            input.dismiss()
                        }
                        sending = false
                    }
                }
            }
        } label: {
            Label(String(localized: "Share live location (while open)", bundle: .module), systemImage: "dot.radiowaves.left.and.right")
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.haloSecondary(.small))
        .haloGlass(.regular.interactive(), in: .capsule)
        .disabled(current == nil || model.isSharingLiveLocation)
        .accessibilityIdentifier("share-live-location")
    }

    private func liveDurationLabel(_ duration: LiveLocationDuration) -> String {
        switch duration {
        case .fifteenMinutes: String(localized: "For 15 minutes", bundle: .module)
        case .oneHour: String(localized: "For 1 hour", bundle: .module)
        case .eightHours: String(localized: "For 8 hours", bundle: .module)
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

/// The poll form: question, 2–20 answers, multiple choice, hidden results (opened from More).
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
                if let error = model.composer.sendError, !sending {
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
