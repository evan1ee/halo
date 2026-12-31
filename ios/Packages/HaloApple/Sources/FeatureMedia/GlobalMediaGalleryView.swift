#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Global Media Gallery screen opened from the preset non-Matrix room entry in the room list.
public struct GlobalMediaGalleryView: View {
    @Bindable private var model: GlobalMediaGalleryViewModel
    private let onJumpToMessage: (RoomID, EventID) -> Void
    private let onSaveAsSticker: (@MainActor (Data, String) -> Void)?
    @State private var selectedItem: GlobalMediaItem?
    @State private var visibleSectionIDs: Set<String> = []
    @State private var visibleFileIDs: [String: Set<String>] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        model: GlobalMediaGalleryViewModel,
        onJumpToMessage: @escaping (RoomID, EventID) -> Void = { _, _ in },
        onSaveAsSticker: (@MainActor (Data, String) -> Void)? = nil
    ) {
        self.model = model
        self.onJumpToMessage = onJumpToMessage
        self.onSaveAsSticker = onSaveAsSticker
    }

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 140 : 110), spacing: 2)]
    }

    private var hasActiveFilters: Bool {
        model.filter != .all || model.selectedRoomID != nil || !model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var currentDateTitle: String {
        if let active = model.sections.first(where: { visibleSectionIDs.contains($0.id) }) {
            return active.title
        }
        return model.sections.first?.title ?? String(localized: "Media", bundle: .module)
    }

    public var body: some View {
        Group {
            if model.filter == .files {
                filesList
            } else {
                mediaGrid
            }
        }
        .overlay {
            if model.isLoading && model.items.isEmpty {
                LoadingState(model.filter == .files ? .rows(count: 6) : .grid(columns: 3, count: 9))
                    .padding(.horizontal, model.filter == .files ? HaloSpacing.l : 0)
            } else if let error = model.error, model.items.isEmpty {
                ErrorState(title: String(localized: "Couldn't load media", bundle: .module), message: error) {
                    Task { await model.load() }
                }
            } else if model.filteredItems.isEmpty && !model.hasMore && model.error == nil {
                EmptyState(
                    icon: "photo.on.rectangle.angled",
                    title: emptyTitle,
                    message: emptyDescription,
                    actionTitle: hasActiveFilters ? String(localized: "Clear filters", bundle: .module) : nil
                ) {
                    model.filter = .all
                    model.selectedRoomID = nil
                    model.searchText = ""
                }
            } else if model.filteredItems.isEmpty && model.hasMore && !model.isLoading && !model.isLoadingMore && model.error == nil {
                EmptyState(
                    icon: "photo.on.rectangle.angled",
                    title: emptyTitle,
                    message: String(localized: "No matches in the chats loaded so far. Load older chats to keep looking.", bundle: .module),
                    actionTitle: String(localized: "Load more chats", bundle: .module)
                ) {
                    Task { await model.loadMore() }
                }
            }
        }
        .haloLoadingFade(model.isLoading && model.items.isEmpty)
        .navigationTitle("")
        .searchable(text: $model.searchText, prompt: String(localized: "Search photos, files, chats", bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        #endif
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(currentDateTitle)
                    .haloNumericTextTransition(reduceMotion: reduceMotion)
                    .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: currentDateTitle)
                    .haloToolbarTitle()
            }
            .sharedBackgroundVisibility(.hidden)
            #if os(iOS)
            ToolbarItemGroup(placement: .topBarTrailing) {
                fileTypeFilterMenu
                roomFilterMenu
            }
            #else
            ToolbarItemGroup(placement: .primaryAction) {
                fileTypeFilterMenu
                roomFilterMenu
            }
            #endif
        }
        .sheet(item: $selectedItem) { entry in
            let list = model.filteredItems.isEmpty ? [entry] : model.filteredItems
            let byID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
            let items = list.map { item -> PagedMediaItem in
                let symbol: String = switch item.item.attachment.kind {
                case .image: "photo"
                case .video: "video.fill"
                case .audio: "waveform"
                case .file: "doc.fill"
                }
                return PagedMediaItem(
                    id: item.id,
                    title: item.item.attachment.body,
                    caption: "\(item.roomName) · \(item.item.senderName)",
                    fallbackSymbol: symbol,
                    kind: PagedMediaItem.Kind(item.item.attachment.kind)
                )
            }
            PagedPhotoViewer(
                items: items,
                initialID: entry.id,
                loadImageFile: { media in
                    guard let target = byID[media.id] else { return nil }
                    return await model.fullImageFile(target)
                },
                exportItem: { media in
                    guard let target = byID[media.id] else { return nil }
                    return await model.exportMediaFile(target)
                },
                onJumpToMessage: { media in
                    guard let target = byID[media.id] else { return }
                    selectedItem = nil
                    onJumpToMessage(target.roomID, target.item.eventID)
                },
                onSaveAsSticker: onSaveAsSticker.map { save in
                    { data, filename in
                        selectedItem = nil
                        save(data, filename)
                    }
                }
            )
        }
        .task {
            if model.items.isEmpty {
                await model.load()
            }
        }
        .refreshable {
            await model.load()
        }
        .onDisappear {
            Task { await model.closeSessions() }
        }
    }

    private var emptyTitle: String {
        if !model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(localized: "No matching media", bundle: .module)
        }
        switch model.filter {
        case .all: return String(localized: "No media yet", bundle: .module)
        case .photos: return String(localized: "No photos yet", bundle: .module)
        case .videos: return String(localized: "No videos yet", bundle: .module)
        case .files: return String(localized: "No files or audio yet", bundle: .module)
        }
    }

    private var emptyDescription: String {
        if !model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return String(localized: "Try a different search term or clear your filters.", bundle: .module)
        }
        if model.selectedRoomID != nil {
            return String(localized: "Try switching the room filter or pulling to refresh.", bundle: .module)
        }
        return String(localized: "Photos, videos, and files from your rooms will appear here.", bundle: .module)
    }

    @ViewBuilder
    private var fileTypeFilterMenu: some View {
        Menu {
            ForEach(GlobalMediaFilter.allCases) { kind in
                Button {
                    model.filter = kind
                } label: {
                    if model.filter == kind {
                        Label(kind.title, systemImage: "checkmark")
                    } else {
                        Label(kind.title, systemImage: Self.filterSymbol(for: kind))
                    }
                }
            }
        } label: {
            Image(systemName: Self.filterButtonSymbol(for: model.filter))
                .foregroundStyle(model.filter == .all ? HaloColor.textPrimary : HaloColor.accent)
        }
        .accessibilityLabel(String(localized: "Filter by type", bundle: .module))
        .accessibilityIdentifier("global-media-type-filter")
    }

    private static func filterSymbol(for kind: GlobalMediaFilter) -> String {
        switch kind {
        case .all: "photo.on.rectangle.angled"
        case .photos: "photo"
        case .videos: "video"
        case .files: "doc"
        }
    }

    private static func filterButtonSymbol(for kind: GlobalMediaFilter) -> String {
        switch kind {
        case .all: "photo.on.rectangle.angled"
        case .photos: "photo.fill"
        case .videos: "video.fill"
        case .files: "doc.fill"
        }
    }

    @ViewBuilder
    private var roomFilterMenu: some View {
        Menu {
            Button {
                model.selectedRoomID = nil
            } label: {
                if model.selectedRoomID == nil {
                    Label(String(localized: "All Rooms", bundle: .module), systemImage: "checkmark")
                } else {
                    Text("All Rooms", bundle: .module)
                }
            }
            if !model.availableRooms.isEmpty {
                Divider()
                ForEach(model.availableRooms, id: \.id) { room in
                    Button {
                        model.selectedRoomID = room.id
                    } label: {
                        if model.selectedRoomID == room.id {
                            Label(room.name, systemImage: "checkmark")
                        } else {
                            Text(room.name)
                        }
                    }
                }
            }
        } label: {
            Image(systemName: model.selectedRoomID == nil
                ? "bubble.left.and.bubble.right"
                : "bubble.left.and.bubble.right.fill")
                .foregroundStyle(model.selectedRoomID == nil ? HaloColor.textPrimary : HaloColor.accent)
        }
        .accessibilityLabel(String(localized: "Filter by chat", bundle: .module))
        .accessibilityIdentifier("global-media-room-filter")
    }

    private var mediaGrid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if let roomID = model.selectedRoomID, let roomName = model.availableRooms.first(where: { $0.id == roomID })?.name {
                    HStack(spacing: HaloSpacing.s) {
                        Button {
                            model.selectedRoomID = nil
                        } label: {
                            HStack(spacing: HaloSpacing.xs) {
                                Text(roomName).lineLimit(1)
                                Image(systemName: "xmark").font(HaloTypography.captionEmphasis)
                            }
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.accent)
                            .padding(.horizontal, HaloSpacing.m)
                            .padding(.vertical, HaloSpacing.xs)
                            .background(HaloColor.accent.opacity(0.14), in: .capsule)
                            .overlay(Capsule().strokeBorder(HaloColor.accent.opacity(0.35), lineWidth: 1))
                            .frame(minHeight: 36)
                        }
                        .buttonStyle(.haloPress)
                        .accessibilityLabel(String(localized: "Clear room filter: \(roomName)", bundle: .module))
                        Spacer()
                    }
                    .padding(.horizontal)
                }
                if let error = model.error, !model.items.isEmpty {
                    ErrorState(layout: .inline, title: String(localized: "Couldn't refresh media", bundle: .module), message: error) {
                        Task { await model.load() }
                    }
                    .padding(.horizontal)
                }
                ForEach(model.sections) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(section.title)
                            .font(HaloTypography.headline)
                            .padding(.horizontal)
                            .accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: gridColumns, spacing: 2) {
                            ForEach(section.items) { entry in
                                Button {
                                    selectedItem = entry
                                } label: {
                                    GlobalMediaGridTile(entry: entry) {
                                        await model.thumbnailData(for: entry.item.attachment, size: 400)
                                    }
                                }
                                .buttonStyle(.haloPress)
                                .accessibilityLabel("\(entry.item.attachment.body), \(entry.roomName)")
                            }
                        }
                    }
                    .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                        if isVisible {
                            visibleSectionIDs.insert(section.id)
                        } else {
                            visibleSectionIDs.remove(section.id)
                        }
                    }
                }
                if model.hasMore {
                    HStack {
                        Spacer()
                        if model.isLoadingMore {
                            ProgressView()
                                .accessibilityLabel(String(localized: "Loading more media", bundle: .module))
                        } else {
                            Button(String(localized: "Load more", bundle: .module)) {
                                Task { await model.loadMore() }
                            }
                            .accessibilityIdentifier("global-media-load-more")
                        }
                        Spacer()
                    }
                    .padding(.vertical, HaloSpacing.m)
                    .onAppear {
                        Task { await model.loadMore() }
                    }
                }
            }
            .padding(.vertical, 8)
        }
        #if os(iOS)
        .haloTopFade()
        #endif
        .accessibilityIdentifier("global-media-grid")
    }

    private var filesList: some View {
        HaloGroupedList {
            if let roomID = model.selectedRoomID, let roomName = model.availableRooms.first(where: { $0.id == roomID })?.name {
                Section {
                    HStack(spacing: HaloSpacing.s) {
                        Button {
                            model.selectedRoomID = nil
                        } label: {
                            HStack(spacing: HaloSpacing.xs) {
                                Text(roomName).lineLimit(1)
                                Image(systemName: "xmark").font(HaloTypography.captionEmphasis)
                            }
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.accent)
                            .padding(.horizontal, HaloSpacing.m)
                            .padding(.vertical, HaloSpacing.xs)
                            .background(HaloColor.accent.opacity(0.14), in: .capsule)
                            .overlay(Capsule().strokeBorder(HaloColor.accent.opacity(0.35), lineWidth: 1))
                            .frame(minHeight: 36)
                        }
                        .buttonStyle(.haloPress)
                        .accessibilityLabel(String(localized: "Clear chat filter: \(roomName)", bundle: .module))
                        Spacer()
                    }
                    .listRowInsets(EdgeInsets(top: HaloSpacing.xs, leading: HaloSpacing.l, bottom: HaloSpacing.xs, trailing: HaloSpacing.l))
                    .listRowBackground(Color.clear)
                }
            }
            if let error = model.error, !model.items.isEmpty {
                Section {
                    ErrorState(layout: .inline, title: String(localized: "Couldn't refresh media", bundle: .module), message: error) {
                        Task { await model.load() }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            ForEach(model.sections) { section in
                Section(section.title) {
                    ForEach(section.items) { entry in
                        Button {
                            selectedItem = entry
                        } label: {
                            HStack(spacing: HaloSpacing.m) {
                                FeatureIconBadge(
                                    systemName: entry.item.attachment.kind == .audio ? "waveform" : "doc.fill",
                                    tone: entry.item.attachment.kind == .audio ? .orange : .blue,
                                    size: 40
                                )
                                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                                    Text(entry.item.attachment.body)
                                        .font(HaloTypography.subheadline)
                                        .foregroundStyle(HaloColor.textPrimary)
                                        .lineLimit(1)
                                    HStack(spacing: HaloSpacing.xs) {
                                        Text(entry.roomName)
                                            .font(HaloTypography.caption)
                                            .foregroundStyle(HaloColor.textSecondary)
                                            .lineLimit(1)
                                        Text("· \(entry.item.senderName)")
                                            .font(HaloTypography.caption)
                                            .foregroundStyle(HaloColor.textSecondary)
                                            .lineLimit(1)
                                        if let size = entry.item.attachment.size {
                                            Text("· \(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))")
                                                .font(HaloTypography.caption)
                                                .foregroundStyle(HaloColor.textSecondary)
                                        }
                                    }
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(.haloPressRow)
                        .onAppear {
                            var ids = visibleFileIDs[section.id, default: []]
                            ids.insert(entry.id)
                            visibleFileIDs[section.id] = ids
                            visibleSectionIDs.insert(section.id)
                        }
                        .onDisappear {
                            var ids = visibleFileIDs[section.id, default: []]
                            ids.remove(entry.id)
                            visibleFileIDs[section.id] = ids
                            if ids.isEmpty { visibleSectionIDs.remove(section.id) }
                        }
                    }
                }
            }
            if model.hasMore {
                Section {
                    HStack {
                        Spacer()
                        if model.isLoadingMore {
                            ProgressView()
                                .accessibilityLabel(String(localized: "Loading more media", bundle: .module))
                        } else {
                            Button(String(localized: "Load more", bundle: .module)) {
                                Task { await model.loadMore() }
                            }
                            .accessibilityIdentifier("global-media-files-load-more")
                        }
                        Spacer()
                    }
                    .onAppear {
                        Task { await model.loadMore() }
                    }
                }
            }
        }
        #if os(iOS)
        .haloTopFade()
        #endif
        .accessibilityIdentifier("global-media-files")
    }
}

private extension PagedMediaItem.Kind {
    init(_ kind: MediaKind) {
        self = switch kind {
        case .image: .photo
        case .video: .video
        case .audio: .audio
        case .file: .file
        }
    }
}

private struct GlobalMediaGridTile: View {
    let entry: GlobalMediaItem
    let load: @MainActor () async -> Data?

    private var previewRef: MediaRef? {
        switch entry.item.attachment.kind {
        case .image: entry.item.attachment.thumbnail ?? entry.item.attachment.source
        case .video: entry.item.attachment.thumbnail
        case .audio, .file: nil
        }
    }

    private var symbol: String {
        switch entry.item.attachment.kind {
        case .image: "photo"
        case .video: "video.fill"
        case .audio: "waveform"
        case .file: "doc.fill"
        }
    }

    var body: some View {
        let attachment = entry.item.attachment
        MediaGridTile(
            symbol: symbol,
            filename: attachment.kind == .file || attachment.kind == .audio ? attachment.body : nil,
            isVideo: attachment.kind == .video,
            reference: previewRef,
            blur: {
                attachment.blurhash.flatMap { BlurHashDecoder.decode($0, width: 24, height: 24) }
                    .map { RGBAPlaceholderImage(width: $0.width, height: $0.height, rgba: $0.rgba) }
            },
            load: load)
    }
}
#endif
