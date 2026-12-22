#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A feature that gathers one kind of thing from every chat, opened from the chat list's "Your collections" row.
public enum RoomCollection: String, CaseIterable, Identifiable, Sendable {
    case mediaGallery, daylog, cards, points

    /// The row's accessibility identifier.
    public var id: String {
        switch self {
        case .mediaGallery: "preset-media-gallery"
        case .daylog: "preset-lifeshare"
        case .cards: "preset-cards"
        case .points: "preset-points"
        }
    }

    var title: String {
        switch self {
        case .mediaGallery: String(localized: "Media Gallery", bundle: .module)
        case .daylog: String(localized: "Daylog", bundle: .module)
        case .cards: String(localized: "Cards", bundle: .module)
        case .points: String(localized: "Points", bundle: .module)
        }
    }

    var detail: String {
        switch self {
        case .mediaGallery: String(localized: "Photos, videos & files across chats", bundle: .module)
        case .daylog: String(localized: "Today's signals and who you share them with", bundle: .module)
        case .cards: String(localized: "Cards given and received, across chats", bundle: .module)
        case .points: String(localized: "Your points and their history, across chats", bundle: .module)
        }
    }

    var symbol: String {
        switch self {
        case .mediaGallery: "photo.on.rectangle.angled"
        case .daylog: "heart.text.square"
        case .cards: "giftcard"
        case .points: "circle.hexagongrid.fill"
        }
    }

    var tone: FeatureIconTone {
        switch self {
        case .mediaGallery: .blue
        case .daylog: .rose
        case .cards: .violet
        case .points: .amber
        }
    }

    /// What the chat list shows above the chats. Browsing: the one collections row, unless it is hidden in Settings.
    /// Searching: each collection whose title matches, hidden or not, so hiding the row never makes a feature unreachable.
    static func listed(_ available: [RoomCollection], query: String, filter: RoomListFilter, showsRow: Bool) -> (row: Bool, matches: [RoomCollection]) {
        guard filter == .all, !available.isEmpty else { return (false, []) }
        guard !query.isEmpty else { return (showsRow, []) }
        if collectionsTitle.localizedCaseInsensitiveContains(query) { return (false, available) }
        return (false, available.filter { $0.title.localizedCaseInsensitiveContains(query) })
    }

    /// "2 cards waiting for you"; nil when none waits.
    static func waitingNotice(_ cards: Int) -> String? {
        cards > 0 ? String(localized: "\(cards) cards waiting for you", bundle: .module) : nil
    }

    static var collectionsTitle: String { String(localized: "Your collections", bundle: .module) }
}

/// The page behind the chat list's "Your collections" row.
public struct RoomCollectionsView: View {
    private let collections: [RoomCollection]
    private let waitingCards: Int
    private let onOpen: (RoomCollection) -> Void

    public init(collections: [RoomCollection], waitingCards: Int = 0, onOpen: @escaping (RoomCollection) -> Void) {
        self.collections = collections
        self.waitingCards = waitingCards
        self.onOpen = onOpen
    }

    public var body: some View {
        List {
            ForEach(collections) { collection in
                RoomCollectionRow(title: collection.title, detail: collection.detail,
                                  notice: collection == .cards ? RoomCollection.waitingNotice(waitingCards) : nil) {
                    FeatureIconBadge(systemName: collection.symbol, tone: collection.tone, size: RoomListViewModel.rowAvatarSize)
                } action: {
                    onOpen(collection)
                }
                .accessibilityIdentifier(collection.id)
            }
            .listSectionSeparator(.hidden, edges: .top)
        }
        .listStyle(.plain)
        .accessibilityIdentifier("collections")
        .haloGlassHeader(Text("Your collections", bundle: .module))
    }
}

/// A chat-list row that opens a feature instead of a chat: a tinted squircle, the title with a chevron, and what it holds.
struct RoomCollectionRow<Icon: View>: View {
    let title: String
    let detail: String
    /// Something in it needs the person: shown in place of `detail`.
    let notice: String?
    @ViewBuilder let icon: Icon
    let action: () -> Void

    init(title: String, detail: String, notice: String? = nil, @ViewBuilder icon: () -> Icon, action: @escaping () -> Void) {
        self.title = title
        self.detail = detail
        self.notice = notice
        self.icon = icon()
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: HaloSpacing.m) {
                icon
                VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                    HStack {
                        Text(title)
                            .font(HaloTypography.bodyEmphasis)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    // No line limit on either text: at large Dynamic Type they wrap instead of clipping.
                    Text(notice ?? detail)
                        .font(notice == nil ? HaloTypography.meta : HaloTypography.meta.weight(.semibold))
                        .foregroundStyle(notice == nil ? HaloColor.textSecondary : HaloColor.accent)
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            }
            .padding(.vertical, HaloSpacing.xs)
            .frame(minHeight: 56, alignment: .top)
        }
        .foregroundStyle(HaloColor.textPrimary)
        .listRowInsets(RoomListMetrics.rowInsets)
    }
}

/// The collections' own icons, small, in one squircle the size of a chat's avatar.
struct RoomCollectionsIcon: View {
    let collections: [RoomCollection]
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let size = RoomListViewModel.rowAvatarSize
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(16), spacing: HaloSpacing.xs), count: 2), spacing: HaloSpacing.xs) {
            ForEach(collections.prefix(4)) { collection in
                Image(systemName: collection.symbol)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(collection.tone.foregroundColor(dark: colorScheme == .dark, highContrast: contrast == .increased))
                    .frame(width: 16, height: 16)
            }
        }
        .frame(width: size, height: size)
        .background(HaloColor.bgSecondary, in: .rect(cornerRadius: FeatureIconBadge.cornerRadius(for: size), style: .continuous))
        .haloContrastBorder(cornerRadius: FeatureIconBadge.cornerRadius(for: size))
        .accessibilityHidden(true)
    }
}

enum RoomListMetrics {
    /// Closer than the plain list's own insets, so more chats fit on a screen; the row still keeps its 56 pt minimum.
    static let rowInsets = EdgeInsets(top: 4, leading: HaloSpacing.l, bottom: 4, trailing: HaloSpacing.l)
}
#endif
