import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A chat's photos and videos as a grid by month, and its files and audio by name and date. Everything opens in the shared
/// viewer, which saves and shares it.
public struct RoomMediaGalleryView: View {
    private let model: RoomDetailsViewModel
    @State private var kind = RoomMediaKind.photos
    @State private var opened: RoomMediaItem?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 2), count: dynamicTypeSize.isAccessibilitySize ? 2 : 3)
    }

    public init(model: RoomDetailsViewModel) { self.model = model }

    public var body: some View {
        let months = model.months(of: kind)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: HaloSpacing.l) {
                Picker(String(localized: "Filter", bundle: .module), selection: $kind) {
                    ForEach(RoomMediaKind.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, HaloSpacing.l)
                .accessibilityIdentifier("roomMediaKind")

                if let error = model.galleryError, !model.galleryItems.isEmpty {
                    ErrorState(layout: .inline, title: String(localized: "Couldn't load media", bundle: .module), message: error) {
                        Task { await model.loadGallery() }
                    }
                    .padding(.horizontal, HaloSpacing.l)
                }
                ForEach(months) { month in
                    Section {
                        if kind == .photos { grid(month.items) } else { files(month.items) }
                    } header: {
                        Text(month.date, format: .dateTime.month(.wide).year())
                            .font(HaloTypography.headline)
                            .foregroundStyle(HaloColor.textPrimary)
                            .padding(.horizontal, HaloSpacing.l)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                if model.hasMoreGallery { moreRow }
            }
            .padding(.vertical, HaloSpacing.s)
        }
        .haloTopFade()
        .accessibilityIdentifier("room-media")
        .overlay {
            if model.isLoadingGallery && model.galleryItems.isEmpty {
                LoadingState(.grid(columns: 3, count: 9))
            } else if let error = model.galleryError, model.galleryItems.isEmpty {
                ErrorState(title: String(localized: "Couldn't load media", bundle: .module), message: error) {
                    Task { await model.loadGallery() }
                }
            } else if months.isEmpty && !model.hasMoreGallery && model.galleryError == nil {
                EmptyState(icon: kind.symbol, title: kind.emptyTitle)
            }
        }
        .haloLoadingFade(model.isLoadingGallery && model.galleryItems.isEmpty)
        .navigationTitle(String(localized: "Media & Files", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .task { await model.openGallery() }
        .refreshable { await model.loadGallery() }
        .onDisappear { Task { await model.leaveGallery() } }
        .sheet(item: $opened) { item in viewer(item, among: months.flatMap(\.items)) }
    }

    private func grid(_ items: [RoomMediaItem]) -> some View {
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(items) { item in
                Button { opened = item } label: {
                    RoomMediaTile(item: item) { await model.galleryThumbnailData(for: item, pixels: 400) }
                }
                .buttonStyle(.haloPress)
                .accessibilityLabel(item.spokenTitle)
                .accessibilityIdentifier("room-media-tile")
            }
        }
    }

    private func files(_ items: [RoomMediaItem]) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                Button { opened = item } label: {
                    HStack(spacing: HaloSpacing.m) {
                        FeatureIconBadge(systemName: item.attachment.kind == .audio ? "waveform" : "doc.fill", tone: item.attachment.kind == .audio ? .violet : .blue, size: 40)
                        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                            Text(item.attachment.body)
                                .font(HaloTypography.body)
                                .foregroundStyle(HaloColor.textPrimary)
                                .lineLimit(2)
                                .truncationMode(.middle)
                            Text(verbatim: item.fileDetail)
                                .font(HaloTypography.meta)
                                .foregroundStyle(HaloColor.textSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.vertical, HaloSpacing.s)
                    .contentShape(.rect)
                }
                .buttonStyle(.haloPressRow)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("room-media-file")
            }
        }
    }

    private var moreRow: some View {
        Group {
            if model.isLoadingMoreGallery || model.isLoadingGallery {
                ProgressView().accessibilityLabel(String(localized: "Loading more media", bundle: .module))
            } else {
                Button(String(localized: "Load more", bundle: .module)) { Task { await model.loadMoreGallery() } }
                    .accessibilityIdentifier("room-gallery-load-more")
            }
        }
        .frame(maxWidth: .infinity)
        // One page may hold nothing of the chosen kind, so the row stays on screen without appearing again: the count of what
        // is loaded asks for the next page until something fills the screen or nothing older is left.
        .task(id: "\(kind.rawValue)-\(model.galleryItems.count)-\(model.isLoadingGallery)") { await model.loadMoreGallery() }
    }

    private func viewer(_ item: RoomMediaItem, among items: [RoomMediaItem]) -> some View {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return PagedPhotoViewer(
            items: items.map {
                PagedMediaItem(
                    id: $0.id, title: $0.attachment.body, caption: $0.senderName, fallbackSymbol: $0.symbol, kind: $0.viewerKind)
            },
            initialID: item.id,
            loadImageFile: { [model] media in
                guard let target = byID[media.id] else { return nil }
                return await model.exportMediaFile(target)
            },
            exportItem: { [model] media in
                guard let target = byID[media.id] else { return nil }
                return await model.exportMediaFile(target)
            }
        )
    }
}

/// What the page's segments choose.
public enum RoomMediaKind: String, CaseIterable, Identifiable, Sendable {
    case photos, files, audio
    public var id: String { rawValue }

    func contains(_ item: RoomMediaItem) -> Bool {
        switch self {
        case .photos: item.attachment.kind == .image || item.attachment.kind == .video
        case .files: item.attachment.kind == .file
        case .audio: item.attachment.kind == .audio
        }
    }

    var title: String {
        switch self {
        case .photos: String(localized: "Photos & Videos", bundle: .module)
        case .files: String(localized: "Files", bundle: .module)
        case .audio: String(localized: "Audio", bundle: .module)
        }
    }

    var emptyTitle: String {
        switch self {
        case .photos: String(localized: "No photos or videos yet", bundle: .module)
        case .files: String(localized: "No files yet", bundle: .module)
        case .audio: String(localized: "No audio yet", bundle: .module)
        }
    }

    var symbol: String {
        switch self {
        case .photos: "photo.on.rectangle.angled"
        case .files: "doc"
        case .audio: "waveform"
        }
    }
}

/// A photo or video of the chat, in the grid and on the info page's card.
struct RoomMediaTile: View {
    let item: RoomMediaItem
    let load: @MainActor () async -> Data?

    var body: some View {
        MediaGridTile(
            symbol: item.symbol, isVideo: item.attachment.kind == .video,
            reference: item.attachment.thumbnail ?? (item.attachment.kind == .image ? item.attachment.source : nil),
            blur: {
                item.attachment.blurhash.flatMap { BlurHashDecoder.decode($0, width: 24, height: 24) }
                    .map { RGBAPlaceholderImage(width: $0.width, height: $0.height, rgba: $0.rgba) }
            },
            load: load)
    }
}

extension RoomMediaItem {
    var viewerKind: PagedMediaItem.Kind {
        switch attachment.kind {
        case .image: .photo
        case .video: .video
        case .audio: .audio
        case .file: .file
        }
    }

    var symbol: String {
        switch attachment.kind {
        case .image: "photo"
        case .video: "video.fill"
        case .audio: "waveform"
        case .file: "doc.fill"
        }
    }

    private var day: String { timestamp.formatted(date: .abbreviated, time: .omitted) }

    /// A picture's file name says nothing ("IMG_0042.jpg"): who sent it and when does.
    var spokenTitle: String {
        attachment.kind == .video
            ? String(localized: "Video from \(senderName), \(day)", bundle: .module)
            : String(localized: "Photo from \(senderName), \(day)", bundle: .module)
    }

    var fileDetail: String {
        [senderName, day, attachment.size.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) }]
            .compactMap(\.self).joined(separator: " · ")
    }
}
