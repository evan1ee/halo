#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// A feature that gathers one kind of thing from every chat, opened from the chat list's "Services" row.
public enum RoomCollection: String, CaseIterable, Identifiable, Sendable {
    case today, mediaGallery, daylog, cards, todos, expenses, badges, points

    /// The row's accessibility identifier.
    public var id: String {
        switch self {
        case .today: "preset-today"
        case .mediaGallery: "preset-media-gallery"
        case .daylog: "preset-lifeshare"
        case .cards: "preset-cards"
        case .todos: "preset-todos"
        case .expenses: "preset-expenses"
        case .badges: "preset-badges"
        case .points: "preset-points"
        }
    }

    public var title: String {
        switch self {
        case .today: String(localized: "Today", bundle: .module)
        case .mediaGallery: String(localized: "Media Gallery", bundle: .module)
        case .daylog: String(localized: "Daylog", bundle: .module)
        case .cards: String(localized: "Cards", bundle: .module)
        case .todos: String(localized: "To-dos", bundle: .module)
        case .expenses: String(localized: "Expenses", bundle: .module)
        case .badges: String(localized: "Badges", bundle: .module)
        case .points: String(localized: "Points", bundle: .module)
        }
    }

    public var detail: String {
        switch self {
        case .today: String(localized: "To-dos and reminders that are due", bundle: .module)
        case .mediaGallery: String(localized: "Photos, videos & files across chats", bundle: .module)
        case .daylog: String(localized: "Today's signals and who you share them with", bundle: .module)
        case .cards: String(localized: "Cards given and received, across chats", bundle: .module)
        case .todos: String(localized: "Checklists and to-dos, across chats", bundle: .module)
        case .expenses: String(localized: "Shared expenses, across chats", bundle: .module)
        case .badges: String(localized: "Badges you were awarded, across chats", bundle: .module)
        case .points: String(localized: "Your points and their history, across chats", bundle: .module)
        }
    }

    public var symbol: String {
        switch self {
        case .today: "sun.max"
        case .mediaGallery: "photo.on.rectangle.angled"
        case .daylog: "heart.text.square"
        case .cards: "giftcard"
        case .todos: "checklist"
        case .expenses: "dollarsign.circle"
        case .badges: "rosette"
        case .points: "circle.hexagongrid.fill"
        }
    }

    var tone: FeatureIconTone {
        switch self {
        case .today: .amber
        case .mediaGallery: .blue
        case .daylog: .rose
        case .cards: .violet
        case .todos: .teal
        case .expenses: .green
        case .badges: .teal
        case .points: .amber
        }
    }

    /// What the chat list shows for Services. Browsing: the Services row under All Chats only (not inside a Space), unless hidden in Settings.
    /// Searching: each collection whose title matches, hidden or not, so hiding the row never makes a feature unreachable.
    static func listed(
        _ available: [RoomCollection],
        query: String,
        filter: RoomListFilter,
        showsRow: Bool,
        inSpace: Bool = false
    ) -> (row: Bool, matches: [RoomCollection]) {
        guard filter == .all, !available.isEmpty else { return (false, []) }
        guard !query.isEmpty else { return (showsRow && !inSpace, []) }
        if collectionsTitle.localizedCaseInsensitiveContains(query) { return (false, available) }
        return (false, available.filter { $0.title.localizedCaseInsensitiveContains(query) })
    }

    enum RoomListEntry: Identifiable, Equatable {
        case room(RoomListViewModel.Row)
        case services

        var id: String {
            switch self {
            case .room(let row): "room:\(row.id.rawValue)"
            case .services: "services"
            }
        }
    }

    /// Inserts Services among non-invite, non-favourite rooms by `servicesActivity` (newest first).
    /// Favourites always stay ahead of Services. When Services is older than every visible row (or has no activity),
    /// it is appended once all rooms are loaded (`!hasMoreRooms`) and omitted while newer pages are still ahead.
    static func entries(
        rows: [RoomListViewModel.Row],
        showServices: Bool,
        servicesActivity: Date?,
        hasMoreRooms: Bool = false
    ) -> [RoomListEntry] {
        guard showServices else { return rows.map(RoomListEntry.room) }
        let firstRegular = rows.firstIndex { !$0.isInvite && !$0.isFavourite } ?? rows.endIndex
        var result: [RoomListEntry] = rows.map(RoomListEntry.room)
        if let servicesActivity {
            if let insertAt = (firstRegular..<rows.endIndex).first(where: { index in
                guard let roomActivity = rows[index].lastActivity else { return true }
                return servicesActivity >= roomActivity
            }) {
                result.insert(.services, at: insertAt)
                return result
            }
        }
        if !hasMoreRooms {
            result.append(.services)
        }
        return result
    }

    /// "2 cards waiting for you"; nil when none waits.
    static func waitingNotice(_ cards: Int) -> String? {
        cards > 0 ? String(localized: "\(cards) cards waiting for you", bundle: .module) : nil
    }

    /// "3 things for today"; nil when nothing is due.
    static func dueNotice(_ due: Int) -> String? {
        due > 0 ? String(localized: "\(due) things for today", bundle: .module) : nil
    }

    /// What a collection's own row says instead of what it holds.
    func notice(waitingCards: Int, dueToday: Int) -> String? {
        switch self {
        case .today: Self.dueNotice(dueToday)
        case .cards: Self.waitingNotice(waitingCards)
        default: nil
        }
    }

    /// What the one "Services" row says: today first, then the cards.
    static func rowNotice(waitingCards: Int, dueToday: Int) -> String? {
        let notices = [dueNotice(dueToday), waitingNotice(waitingCards)].compactMap(\.self)
        return notices.isEmpty ? nil : notices.joined(separator: " · ")
    }

    static var collectionsTitle: String { String(localized: "Services", bundle: .module) }
}

/// The page behind the chat list's "Services" row.
public struct RoomCollectionsView: View {
    private let collections: [RoomCollection]
    private let waitingCards: Int
    private let dueToday: Int
    private let onOpen: (RoomCollection) -> Void
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    public init(collections: [RoomCollection], waitingCards: Int = 0, dueToday: Int = 0, onOpen: @escaping (RoomCollection) -> Void) {
        self.collections = collections
        self.waitingCards = waitingCards
        self.dueToday = dueToday
        self.onOpen = onOpen
    }

    public var body: some View {
        Group {
            if horizontalSizeClass == .regular {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: HaloSpacing.m)],
                        spacing: HaloSpacing.m
                    ) {
                        ForEach(collections) { collection in
                            RoomCollectionCard(
                                collection: collection,
                                notice: collection.notice(waitingCards: waitingCards, dueToday: dueToday)
                            ) {
                                onOpen(collection)
                            }
                        }
                    }
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.vertical, HaloSpacing.m)
                    .frame(maxWidth: HaloLayout.collectionGridMaxWidth)
                    .frame(maxWidth: .infinity)
                }
                .background(HaloColor.bgPrimary)
            } else {
                List {
                    ForEach(collections) { collection in
                        RoomCollectionRow(title: collection.title, detail: collection.detail,
                                          notice: collection.notice(waitingCards: waitingCards, dueToday: dueToday)) {
                            FeatureIconBadge(systemName: collection.symbol, tone: collection.tone, size: RoomListViewModel.rowAvatarSize)
                        } action: {
                            onOpen(collection)
                        }
                        .accessibilityIdentifier(collection.id)
                    }
                    .listSectionSeparator(.hidden, edges: .top)
                }
                .listStyle(.plain)
            }
        }
        .accessibilityIdentifier("collections")
        .haloGlassHeader(Text("Services", bundle: .module), surface: horizontalSizeClass == .regular ? .bgPrimary : .plain)
    }
}

/// Grid card used by Services on regular-width iPad / Mac screens.
struct RoomCollectionCard: View {
    let collection: RoomCollection
    let notice: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                HStack(alignment: .top) {
                    FeatureIconBadge(systemName: collection.symbol, tone: collection.tone, size: 46)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                    Text(collection.title)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .lineLimit(1)
                    Text(notice ?? collection.detail)
                        .font(notice == nil ? HaloTypography.subheadline : HaloTypography.subheadline.weight(.semibold))
                        .foregroundStyle(notice == nil ? HaloColor.textSecondary : HaloColor.accent)
                        .lineLimit(2, reservesSpace: true)  // a one-line card was shorter than the others in its row
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(HaloSpacing.l)
            .frame(maxWidth: .infinity, minHeight: 136, alignment: .topLeading)
            .background(HaloSurfaceFill(), in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
                    .strokeBorder(HaloColor.textSecondary.opacity(0.10), lineWidth: 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
        }
        .buttonStyle(.haloPress)
        #if os(iOS)
        .hoverEffect(.lift)
        #endif
        .accessibilityIdentifier(collection.id)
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        title: String,
        detail: String,
        notice: String? = nil,
        @ViewBuilder icon: () -> Icon,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.detail = detail
        self.notice = notice
        self.icon = icon()
        self.action = action
    }

    var body: some View {
        let isAccessibility = dynamicTypeSize.isAccessibilitySize
        Button(action: action) {
            HStack(alignment: isAccessibility ? .top : .center, spacing: 14) {
                icon
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(title)
                            .font(HaloTypography.bodyEmphasis)
                            .lineLimit(isAccessibility ? nil : 1)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    // One line at standard Dynamic Type to match chat rows; wraps at accessibility sizes.
                    Text(notice ?? detail)
                        .font(notice == nil ? HaloTypography.subheadline : HaloTypography.subheadline.weight(.semibold))
                        .foregroundStyle(notice == nil ? HaloColor.textSecondary : HaloColor.accent)
                        .lineLimit(isAccessibility ? nil : 1)
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            }
            .padding(.vertical, 10)
            .frame(minHeight: 68, alignment: isAccessibility ? .top : .center)
        }
        .buttonStyle(.haloPressRow)
        .foregroundStyle(HaloColor.textPrimary)
        .listRowInsets(RoomListMetrics.rowInsets)
        .listRowSeparator(.hidden)
    }
}

enum RoomListMetrics {
    /// Airy vertical breathing room matching Proposal A (78 pt+ row pitch with 52 pt avatars).
    static let rowInsets = EdgeInsets(top: 5, leading: HaloSpacing.l, bottom: 5, trailing: HaloSpacing.l)
}
#endif
