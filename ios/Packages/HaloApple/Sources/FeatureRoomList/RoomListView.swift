#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

public struct RoomListView<SearchResults: View>: View {
    @Bindable private var model: RoomListViewModel
    private let searchQuery: String
    private let showsRoomMatches: Bool
    private let onSelect: (RoomID) -> Void
    private let selectedRoom: RoomID?
    private let onRoomInfo: ((RoomID) -> Void)?
    private let onMediaGallery: (() -> Void)?
    private let onLifeShare: (() -> Void)?
    private let onCards: (() -> Void)?
    private let onPoints: (() -> Void)?
    private let searchResults: SearchResults
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var previousTopIDs: [RoomID]?

    /// `onSelect` is called when a room is tapped; `onRoomInfo` opens the room info page from a row's context menu;
    /// `onMediaGallery` opens the preset non-Matrix Global Media Gallery entry (D83); `onLifeShare`, `onCards` and `onPoints`
    /// open LifeShare (ADR-0029), the Card Collection (ADR-0030) and the Coin wallet (D190) from preset rows of the same kind
    /// (nil hides one);
    /// `searchQuery` filters rooms by name while typing and `searchResults` embeds a "Messages" section (D85).
    /// Navigation itself belongs to the composition root.
    public init(
        model: RoomListViewModel,
        searchQuery: String = "",
        showsRoomMatches: Bool = true,
        selectedRoom: RoomID? = nil,
        onRoomInfo: ((RoomID) -> Void)? = nil,
        onMediaGallery: (() -> Void)? = nil,
        onLifeShare: (() -> Void)? = nil,
        onCards: (() -> Void)? = nil,
        onPoints: (() -> Void)? = nil,
        onSelect: @escaping (RoomID) -> Void = { _ in },
        @ViewBuilder searchResults: () -> SearchResults
    ) {
        self.model = model
        self.searchQuery = searchQuery
        self.showsRoomMatches = showsRoomMatches
        self.selectedRoom = selectedRoom
        self.onRoomInfo = onRoomInfo
        self.onMediaGallery = onMediaGallery
        self.onLifeShare = onLifeShare
        self.onCards = onCards
        self.onPoints = onPoints
        self.onSelect = onSelect
        self.searchResults = searchResults()
    }

    public init(
        model: RoomListViewModel,
        searchQuery: String = "",
        onRoomInfo: ((RoomID) -> Void)? = nil,
        onMediaGallery: (() -> Void)? = nil,
        onSelect: @escaping (RoomID) -> Void = { _ in }
    ) where SearchResults == EmptyView {
        self.init(
            model: model,
            searchQuery: searchQuery,
            onRoomInfo: onRoomInfo,
            onMediaGallery: onMediaGallery,
            onSelect: onSelect,
            searchResults: { EmptyView() }
        )
    }

    /// One entry above the chats that isn't a chat: a feature across every chat.
    struct Preset: Identifiable {
        let id: String
        let title: String
        let detail: String
        let symbol: String
        let action: () -> Void
    }

    private var presetEntries: [Preset] {
        var entries: [Preset] = []
        if let onMediaGallery {
            entries.append(Preset(id: "preset-media-gallery", title: String(localized: "Media Gallery", bundle: .module),
                                  detail: String(localized: "Photos, videos & files across rooms", bundle: .module),
                                  symbol: "photo.on.rectangle.angled", action: onMediaGallery))
        }
        if let onLifeShare {
            entries.append(Preset(id: "preset-lifeshare", title: String(localized: "LifeShare", bundle: .module),
                                  detail: String(localized: "Today's signals and who you share them with", bundle: .module),
                                  symbol: "heart.text.square", action: onLifeShare))
        }
        if let onCards {
            entries.append(Preset(id: "preset-cards", title: String(localized: "Cards", bundle: .module),
                                  detail: String(localized: "Cards given and received, across rooms", bundle: .module),
                                  symbol: "giftcard", action: onCards))
        }
        if let onPoints {
            entries.append(Preset(id: "preset-points", title: String(localized: "Points", bundle: .module),
                                  detail: String(localized: "Your points and their history, across rooms", bundle: .module),
                                  symbol: "circle.hexagongrid.fill", action: onPoints))
        }
        return entries
    }

    /// A preset row: the symbol on an accent disc, the title with a chevron, and what it holds.
    private func presetRow(_ preset: Preset) -> some View {
        Button { preset.action() } label: {
            HStack(alignment: .top, spacing: HaloSpacing.m) {
                Image(systemName: preset.symbol)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.onAccent)
                    .frame(width: 52, height: 52)
                    .background(HaloColor.accent, in: Circle())
                VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                    HStack {
                        Text(preset.title)
                            .font(HaloTypography.bodyEmphasis)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(.tertiary)
                    }
                    // No line limit on either text: at large Dynamic Type they wrap instead of clipping.
                    Text(preset.detail)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                    dimensions[.leading]
                }
            }
            .padding(.vertical, HaloSpacing.xs)
            .frame(minHeight: 56, alignment: .top)
        }
        .foregroundStyle(HaloColor.textPrimary)
        .accessibilityIdentifier(preset.id)
    }

    public var body: some View {
        Group {
            switch model.content {
            case .failed(let message):
                ErrorState(title: String(localized: "Couldn't load rooms", bundle: .module), message: message) {
                    Task { await model.retry() }
                }
            case .idle, .loading, .loaded:
                // One `List` for loading and loaded: rows replace the placeholders in place, and nothing is swapped or animated.
                let loadedRows: [RoomListViewModel.Row]? = if case .loaded(_, let rows) = model.content { rows } else { nil }
                let isLoaded = loadedRows != nil
                let rows = loadedRows ?? []
                let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                let visibleRows = trimmedQuery.isEmpty
                    ? rows
                    : (showsRoomMatches ? model.matchingRows(for: trimmedQuery) : [])
                // Preset rows above the chats (Media Gallery D83, Cards, Points): in All only, and while searching only if the title matches.
                let presets = presetEntries.filter { _ in model.effectiveFilter == .all && showsRoomMatches }
                    .filter { trimmedQuery.isEmpty || $0.title.localizedCaseInsensitiveContains(trimmedQuery) }
                let showMediaGallery = !presets.isEmpty
                let hasRoomSection = isLoaded && (trimmedQuery.isEmpty || !visibleRows.isEmpty || showMediaGallery)
                List {
                    if hasRoomSection {
                        Section {
                            ForEach(presets) { preset in presetRow(preset) }
                            ForEach(visibleRows) { row in
                                if row.isInvite {
                                    HStack(alignment: .top, spacing: HaloSpacing.m) {
                                        AvatarView(name: row.name, ref: model.invitePreviews[row.id]?.avatar ?? row.avatar, size: RoomListViewModel.rowAvatarSize, showsOuterFrame: false, cached: { [model] in model.cachedAvatar($0) }) { [model] in await model.avatarData($0) }
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(row.name).fontWeight(.bold).lineLimit(1)
                                            Text(row.inviter.map { String(localized: "Invitation from \($0)", bundle: .module) } ?? String(localized: "Invitation", bundle: .module)).font(.caption).foregroundStyle(.secondary)
                                            if let preview = model.invitePreviews[row.id] {
                                                if let topic = preview.topic, !topic.isEmpty { Text(topic).font(.caption) }
                                                if let members = preview.memberCount {
                                                    Text(String(localized: "\(members) members", bundle: .module)).font(.caption).foregroundStyle(.secondary)
                                                }
                                            } else {
                                                Button(String(localized: "Show details", bundle: .module)) { Task { await model.previewInvite(row.id) } }.font(.caption)
                                                    .accessibilityIdentifier("previewInvite-\(row.name)")
                                            }
                                            HStack {
                                                Button(String(localized: "Accept", bundle: .module)) { Task { await model.acceptInvite(row.id) } }.buttonStyle(.borderedProminent)
                                                Button(String(localized: "Decline", bundle: .module), role: .destructive) { Task { await model.declineInvite(row.id) } }.buttonStyle(.bordered)
                                            }
                                        }
                                        .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                                            dimensions[.leading]
                                        }
                                    }
                                    .padding(.vertical, HaloSpacing.xs)
                                    .accessibilityIdentifier("invite-\(row.name)")
                                } else {
                                    joinedRoomRow(row)
                                }
                            }
                            if model.canShowMore && trimmedQuery.isEmpty {
                                Button(String(localized: "Show more rooms", bundle: .module)) {
                                    Task { await model.showMore() }
                                }
                                .frame(maxWidth: .infinity, alignment: .center)
                                .accessibilityIdentifier("show-more-rooms")
                                .onAppear { Task { await model.showMore() } }
                            }
                        } header: {
                            if !trimmedQuery.isEmpty {
                                Text("Chats", bundle: .module)
                            }
                        }
                        .listSectionSeparator(.hidden, edges: .top)
                    }
                    if isLoaded && trimmedQuery.isEmpty && !model.lowPriorityRows.isEmpty {
                        lowPrioritySection
                    }
                    if isLoaded {
                        searchResults
                    } else {
                        RoomListPlaceholderRows()
                    }
                }
                .listStyle(.plain)
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectHidden(true, for: .top)
                .contentMargins(.top, 8, for: .scrollContent)
                .refreshable { await model.refresh() }
                .accessibilityIdentifier("room-list")
                .onAppear { LaunchTrace.note("rows:appear") }
                .onDisappear { LaunchTrace.note("rows:disappear") }
                .overlay {
                    if isLoaded && trimmedQuery.isEmpty && visibleRows.isEmpty && !showMediaGallery && model.lowPriorityRows.isEmpty {
                        EmptyState(icon: "bubble.left.and.bubble.right", title: Self.emptyTitle(model.effectiveFilter))
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    if model.isFocusFiltering || model.syncNotice != nil {
                        VStack(spacing: 0) {
                            focusBanner
                            syncIndicator
                        }
                    }
                }
                .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.syncNotice)
                .safeAreaInset(edge: .bottom) {
                    if let message = model.actionError {
                        HaloBanner(
                            tone: .danger,
                            icon: "exclamationmark.triangle.fill",
                            message: message,
                            onDismiss: { model.dismissActionError() }
                        )
                    }
                }
            }
        }
        .task { await model.start() }
        .onAppear { Task { await model.refresh() } }
        .onChange(of: model.content, initial: true) { traceContent() }
    }

    /// The collapsible "Low priority" section below the other chats (`m.lowpriority`, M20-18, D149). Collapsed on every launch; its
    /// chats keep their own indicators but don't count in the app badge, so a quiet dot says when it holds something unread.
    private var lowPrioritySection: some View {
        let isExpanded = model.isLowPriorityExpanded
        let hasUnread = model.lowPriorityRows.contains { $0.hasUnread || $0.display != .none }
        return Section {
            if isExpanded {
                ForEach(model.lowPriorityRows) { row in joinedRoomRow(row) }
            }
        } header: {
            Button {
                HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { model.isLowPriorityExpanded.toggle() }
            } label: {
                HStack(spacing: HaloSpacing.s) {
                    Text("Low priority", bundle: .module)
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.textSecondary)
                    Text(verbatim: "\(model.lowPriorityRows.count)")
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                    if hasUnread && !isExpanded { UnreadIndicator(.dot).accessibilityHidden(true) }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.textSecondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .textCase(nil)
            .accessibilityValue(isExpanded ? String(localized: "Expanded", bundle: .module) : String(localized: "Collapsed", bundle: .module))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("low-priority-section")
        }
    }

    private func traceContent() {
        guard LaunchTrace.isEnabled else { return }
        switch model.content {
        case .idle: LaunchTrace.note("list:idle")
        case .loading: LaunchTrace.note("list:loading")
        case .failed: LaunchTrace.note("list:failed")
        case .loaded(_, let rows):
            let top = rows.prefix(5)
            LaunchTrace.note("list:loaded n=\(rows.count) top=\(top.map { String($0.name.prefix(3)) }.joined(separator: "|"))")  // l10n:exempt: debug trace
            let ids = top.map(\.id)
            if let previousTopIDs, previousTopIDs != ids { LaunchTrace.note("list:reorder") }
            previousTopIDs = ids
        }
    }

    /// What an empty list says: no rooms at all, or nothing matching the chosen filter.
    static func emptyTitle(_ filter: RoomListFilter) -> String {
        switch filter {
        case .all: String(localized: "No rooms yet", bundle: .module)
        case .unread: String(localized: "All caught up", bundle: .module)
        case .people: String(localized: "No direct chats", bundle: .module)
        case .rooms: String(localized: "No group rooms", bundle: .module)
        case .favourites: String(localized: "No favourites", bundle: .module)
        case .invites: String(localized: "No invitations", bundle: .module)
        }
    }

    @ViewBuilder private var focusBanner: some View {
        if model.isFocusFiltering, let chats = model.focusChats {
            HStack(spacing: 8) {
                Image(systemName: "moon.fill").font(.footnote).foregroundStyle(.secondary).accessibilityHidden(true)
                Text("Focus: showing \(chats.title.lowercased()) only", bundle: .module).font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Button(String(localized: "Show all chats", bundle: .module)) { model.suspendFocusFilter() }
                    .font(.footnote)
                    .frame(minHeight: 44)  // the footnote text alone is a ~16 pt tap target; HIG asks for 44
                    .contentShape(.rect)
                    .accessibilityIdentifier("focus-show-all")
            }
            .padding(.horizontal)
        }
    }

    @ViewBuilder private var syncIndicator: some View {
        if let notice = model.syncNotice {
            HStack(spacing: 8) {
                Image(systemName: notice.icon)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(notice.text).font(.footnote).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 2)
            .background(HaloColor.bgSecondary, ignoresSafeAreaEdges: [])
            .accessibilityIdentifier("sync-indicator")
            .transition(.opacity)
        }
    }

    private static func indicatorStyle(_ display: DisplayCount) -> UnreadIndicator.Style {
        switch display {
        case .none: .none
        case .dot: .dot
        case .count(let n): .count(n)
        case .mentions(let n): .mentions(n)
        }
    }

    @ViewBuilder
    private func joinedRoomRow(_ row: RoomListViewModel.Row) -> some View {
        let content = Button { onSelect(row.id) } label: {
            RoomRow(
                name: row.name,
                preview: row.preview,
                timestamp: row.lastActivity.map { ActivityTime.text($0) },
                hasUnread: row.hasUnread,
                isMuted: row.isMuted,
                isFavourite: row.isFavourite,
                indicator: Self.indicatorStyle(row.display),
                previewIdentifier: "preview-\(row.name)"
            ) {
                AvatarView(name: row.name, ref: row.avatar, size: RoomListViewModel.rowAvatarSize, showsOuterFrame: false, cached: { [model] in model.cachedAvatar($0) }) { [model] in await model.avatarData($0) }
            }
        }
        .foregroundStyle(HaloColor.textPrimary)

        // The chat open beside the sidebar (iPad, D145). A `List(selection:)` in a `NavigationSplitView` sidebar made the split view
        // reset the detail's stack on every tap, so the highlight and the selected trait are drawn here.
        let isOpen = selectedRoom == row.id
        content
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            .listRowBackground(isOpen ? HaloColor.accent.opacity(0.18) : nil)
            .accessibilityAction(named: row.hasUnread ? String(localized: "Mark read", bundle: .module) : String(localized: "Mark unread", bundle: .module)) {
                Task {
                    if row.hasUnread {
                        await model.markRead(row.id)
                    } else {
                        await model.markUnread(row.id)
                    }
                }
            }
            .accessibilityAction(named: row.isMuted ? String(localized: "Unmute", bundle: .module) : String(localized: "Mute", bundle: .module)) {
                Task { await model.toggleMute(row) }
            }
            .accessibilityAction(named: row.isFavourite ? String(localized: "Unfavourite", bundle: .module) : String(localized: "Favourite", bundle: .module)) {
                Task { await model.toggleFavourite(row) }
            }
            .accessibilityAction(named: row.isLowPriority ? String(localized: "Remove from low priority", bundle: .module) : String(localized: "Low priority", bundle: .module)) {
                Task { await model.toggleLowPriority(row) }
            }
            .swipeActions(edge: .leading) {
                Button { Task { await model.markRead(row.id) } } label: {
                    Label(String(localized: "Read", bundle: .module), systemImage: "envelope.open")
                }
                .tint(HaloColor.accent)
                Button { Task { await model.toggleFavourite(row) } } label: {
                    Label(row.isFavourite ? String(localized: "Unfavourite", bundle: .module) : String(localized: "Favourite", bundle: .module), systemImage: row.isFavourite ? "star.slash" : "star.fill")
                }
                .tint(HaloColor.warning)
            }
            .swipeActions(edge: .trailing) {
                Button { Task { await model.markUnread(row.id) } } label: {
                    Label(String(localized: "Unread", bundle: .module), systemImage: "envelope.badge")
                }
                .tint(HaloColor.attention)
                Button { Task { await model.toggleMute(row) } } label: {
                    Label(row.isMuted ? String(localized: "Unmute", bundle: .module) : String(localized: "Mute", bundle: .module), systemImage: row.isMuted ? "bell" : "bell.slash")
                }
                .tint(HaloColor.textSecondary)
            }
            .contextMenu {
                if let onRoomInfo {
                    Button(String(localized: "Room info", bundle: .module), systemImage: "info.circle") { onRoomInfo(row.id) }
                }
                Button(String(localized: "Mark as read", bundle: .module), systemImage: "envelope.open") { Task { await model.markRead(row.id) } }
                Button(String(localized: "Mark as unread", bundle: .module), systemImage: "envelope.badge") { Task { await model.markUnread(row.id) } }
                Button(row.isFavourite ? String(localized: "Unfavourite", bundle: .module) : String(localized: "Favourite", bundle: .module), systemImage: row.isFavourite ? "star.slash" : "star") {
                    Task { await model.toggleFavourite(row) }
                }
                Button(row.isMuted ? String(localized: "Unmute", bundle: .module) : String(localized: "Mute", bundle: .module), systemImage: row.isMuted ? "bell" : "bell.slash") {
                    Task { await model.toggleMute(row) }
                }
                Button(
                    row.isLowPriority ? String(localized: "Remove from low priority", bundle: .module) : String(localized: "Low priority", bundle: .module),
                    systemImage: row.isLowPriority ? "arrow.up.circle" : "arrow.down.circle"
                ) {
                    Task { await model.toggleLowPriority(row) }
                }
                .accessibilityIdentifier("row-low-priority")
            }
    }
}

/// Toolbar filter icon (`line.3.horizontal.decrease.circle`) that opens the room-list filter menu
/// (All, Unread, People, Rooms, Favourites, Invites) with a checkmark on the active filter.
public struct RoomListFilterMenu: View {
    @Bindable private var model: RoomListViewModel

    private static let options: [(filter: RoomListFilter, title: String, symbol: String)] = [
        (.all, String(localized: "All", bundle: .module), "tray.full"),
        (.unread, String(localized: "Unread", bundle: .module), "envelope.badge"),
        (.people, String(localized: "People", bundle: .module), "person.2"),
        (.rooms, String(localized: "Rooms", bundle: .module), "bubble.left.and.bubble.right"),
        (.favourites, String(localized: "Favourites", bundle: .module), "star"),
        (.invites, String(localized: "Invites", bundle: .module), "envelope.open"),
    ]

    public init(model: RoomListViewModel) { self.model = model }

    public var body: some View {
        Menu {
            ForEach(Self.options, id: \.title) { option in
                Button {
                    model.filter = option.filter
                } label: {
                    if model.filter == option.filter {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Label(option.title, systemImage: option.symbol)
                    }
                }
                .accessibilityIdentifier("filter-\(option.title)")
            }
        } label: {
            Image(systemName: model.filter == .all ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel(String(localized: "Filter rooms", bundle: .module))
        .accessibilityIdentifier("room-filter-menu")
    }
}

/// Loads the avatar bytes for a row, then shows `AvatarCircle`. A picture the caller already has (`cached`) is there in the first frame.
public struct AvatarView: View {
    let name: String
    let ref: MediaRef?
    let size: CGFloat
    let showsOuterFrame: Bool
    let cached: (@MainActor (MediaRef) -> Data?)?
    let load: @Sendable (MediaRef) async -> Data?
    @State private var data: Data?

    public init(
        name: String,
        ref: MediaRef?,
        size: CGFloat = 44,
        showsOuterFrame: Bool = true,
        cached: (@MainActor (MediaRef) -> Data?)? = nil,
        load: @escaping @Sendable (MediaRef) async -> Data?
    ) {
        self.name = name
        self.ref = ref
        self.size = size
        self.showsOuterFrame = showsOuterFrame
        self.cached = cached
        self.load = load
        _data = State(initialValue: ref.flatMap { cached?($0) })
    }

    public var body: some View {
        AvatarCircle(name: name, imageData: data, size: size, showsOuterFrame: showsOuterFrame)
            .onAppear {
                LaunchTrace.noteLimited("avatar:appear", limit: 20)
            }
            .task(id: ref) {
                guard let ref else {
                    data = nil
                    return
                }
                if let hit = cached?(ref) {
                    data = hit
                    return
                }
                if data != nil { LaunchTrace.note("avatar:reset") }
                let appearedEmpty = data == nil
                data = nil
                data = await load(ref)
                if data != nil {
                    LaunchTrace.note("avatar:image")
                    if appearedEmpty { LaunchTrace.note("avatar:late") }
                }
            }
    }
}
#endif
