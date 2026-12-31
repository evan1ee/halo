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
    private let collections: [RoomCollection]
    private let showsCollectionsRow: Bool
    private let waitingCards: Int
    private let dueToday: Int
    private let servicesLastActivity: Date?
    private let isServicesSelected: Bool
    private let isSidebar: Bool
    private let onOpenCollections: () -> Void
    private let onCollection: (RoomCollection) -> Void
    private let onNewChat: (() -> Void)?
    private let onOpenSpace: ((RoomID) -> Void)?
    private let searchResults: SearchResults
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var previousTopIDs: [RoomID]?
    @State private var feedbackTrigger = 0

    /// `onSelect` is called when a room is tapped; `onRoomInfo` opens the room info page from a row's context menu;
    /// `collections` are the features behind the "Services" row (`onOpenCollections`), which `showsCollectionsRow` hides;
    /// `waitingCards` is how many cards need the person's answer and `dueToday` how many things are due, which the row then says;
    /// a search still finds each by its title (`onCollection`);
    /// `isSidebar` says the list stands beside the open chat on iPad and Mac. The list can't tell by itself: a split view gives
    /// its sidebar column the compact size class, so asking for the regular one here was never true;
    /// `searchQuery` filters rooms by name while typing and `searchResults` embeds a "Messages" section.
    /// Navigation itself belongs to the composition root.
    public init(
        model: RoomListViewModel,
        searchQuery: String = "",
        showsRoomMatches: Bool = true,
        selectedRoom: RoomID? = nil,
        onRoomInfo: ((RoomID) -> Void)? = nil,
        collections: [RoomCollection] = [],
        showsCollectionsRow: Bool = true,
        waitingCards: Int = 0,
        dueToday: Int = 0,
        servicesLastActivity: Date? = nil,
        isServicesSelected: Bool = false,
        isSidebar: Bool = false,
        onOpenCollections: @escaping () -> Void = {},
        onCollection: @escaping (RoomCollection) -> Void = { _ in },
        onNewChat: (() -> Void)? = nil,
        onOpenSpace: ((RoomID) -> Void)? = nil,
        onSelect: @escaping (RoomID) -> Void = { _ in },
        @ViewBuilder searchResults: () -> SearchResults
    ) {
        self.model = model
        self.searchQuery = searchQuery
        self.showsRoomMatches = showsRoomMatches
        self.selectedRoom = selectedRoom
        self.onRoomInfo = onRoomInfo
        self.collections = collections
        self.showsCollectionsRow = showsCollectionsRow
        self.waitingCards = waitingCards
        self.dueToday = dueToday
        self.servicesLastActivity = servicesLastActivity
        self.isServicesSelected = isServicesSelected
        self.isSidebar = isSidebar
        self.onOpenCollections = onOpenCollections
        self.onCollection = onCollection
        self.onNewChat = onNewChat
        self.onOpenSpace = onOpenSpace
        self.onSelect = onSelect
        self.searchResults = searchResults()
    }

    public init(
        model: RoomListViewModel,
        searchQuery: String = "",
        onRoomInfo: ((RoomID) -> Void)? = nil,
        onSelect: @escaping (RoomID) -> Void = { _ in }
    ) where SearchResults == EmptyView {
        self.init(
            model: model,
            searchQuery: searchQuery,
            onRoomInfo: onRoomInfo,
            onSelect: onSelect,
            searchResults: { EmptyView() }
        )
    }

    private var collectionsRow: some View {
        let preview = RoomCollection.rowNotice(waitingCards: waitingCards, dueToday: dueToday)
            ?? collections.map(\.title).formatted(.list(type: .and, width: .narrow))
        let content = Button { onOpenCollections() } label: {
            RoomRow(
                name: RoomCollection.collectionsTitle,
                preview: preview,
                timestamp: servicesLastActivity.map { ActivityTime.text($0) },
                hasUnread: false,
                indicator: .none
            ) {
                FeatureIconBadge(systemName: "sparkles.rectangle.stack.fill", tone: .indigo, size: RoomListViewModel.rowAvatarSize)
            }
        }
        .foregroundStyle(HaloColor.textPrimary)
        return SidebarRowChrome(isOpen: isServicesSelected, isSidebar: isSidebar) {
            content
        }
        .accessibilityAddTraits(isServicesSelected ? .isSelected : [])
        .accessibilityIdentifier("preset-collections")
    }

    public var body: some View {
        Group {
            switch model.content {
            case .failed(let message):
                ErrorState(title: String(localized: "Couldn't load chats", bundle: .module), message: message) {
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
                // Invitations wait in the header capsule; the Invites filter and a search by name list them here too.
                let unsplitRows = model.effectiveFilter == .invites || !trimmedQuery.isEmpty ? visibleRows : visibleRows.filter { !$0.isInvite }
                let split = SidebarFaces.split(
                    unsplitRows, isSidebar: isSidebar, isSearching: !trimmedQuery.isEmpty, filter: model.effectiveFilter)
                let listRows = split.rows
                let listed = showsRoomMatches
                    ? RoomCollection.listed(
                        collections,
                        query: trimmedQuery,
                        filter: model.effectiveFilter,
                        showsRow: showsCollectionsRow,
                        inSpace: model.selectedSpaceID != nil
                    )
                    : (row: false, matches: [])
                let showsCollections = listed.row || !listed.matches.isEmpty
                let hasRoomSection = isLoaded && (trimmedQuery.isEmpty || !listRows.isEmpty || showsCollections)
                let entries = RoomCollection.entries(
                    rows: listRows,
                    showServices: listed.row,
                    servicesActivity: servicesLastActivity,
                    hasMoreRooms: model.canShowMore && trimmedQuery.isEmpty
                )
                ScrollViewReader { proxy in List {
                    if isLoaded && trimmedQuery.isEmpty && (!model.joinedSpaces.isEmpty || !model.invitedSpaces.isEmpty) {
                        SpaceSwitcherStrip(model: model, onOpenSpace: onOpenSpace)
                    }
                    if isSidebar && isLoaded && trimmedQuery.isEmpty {
                        RoomListFilterStrip(model: model)
                    }
                    if !split.faces.isEmpty {
                        faces(split.faces)
                    }
                    if hasRoomSection {
                        Section {
                            ForEach(listed.matches) { collection in
                                RoomCollectionRow(title: collection.title, detail: collection.detail) {
                                    FeatureIconBadge(systemName: collection.symbol, tone: collection.tone, size: RoomListViewModel.rowAvatarSize)
                                } action: {
                                    onCollection(collection)
                                }
                                .accessibilityIdentifier(collection.id)
                            }
                            ForEach(entries) { entry in
                                switch entry {
                                case .services:
                                    collectionsRow
                                case .room(let row):
                                    if row.isInvite {
                                        RoomListInviteRow(row: row, model: model)
                                            .listRowSeparator(.hidden)
                                    } else {
                                        joinedRoomRow(row)
                                    }
                                }
                            }
                            if model.canShowMore && trimmedQuery.isEmpty {
                                Button(String(localized: "Show more chats", bundle: .module)) {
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
                    if isLoaded && trimmedQuery.isEmpty && unsplitRows.isEmpty && showsCollections && model.lowPriorityRows.isEmpty {
                        let filter = model.effectiveFilter
                        Section {
                            EmptyState(
                                icon: "bubble.left.and.bubble.right", title: Self.emptyTitle(filter),
                                message: filter == .all
                                    ? String(localized: "Start an encrypted conversation or join with an address.", bundle: .module)
                                    : String(localized: "You're only seeing \(filter.title).", bundle: .module),
                                actionTitle: filter == .all
                                    ? (onNewChat != nil ? String(localized: "New chat", bundle: .module) : nil)
                                    : String(localized: "Show all chats", bundle: .module)
                            ) {
                                if filter == .all { onNewChat?() } else { model.showAllChats() }
                            }
                            .padding(.vertical, HaloSpacing.xl)
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                        }
                    }
                    if isLoaded {
                        searchResults
                    } else {
                        RoomListPlaceholderRows()
                    }
                }
                .listStyle(.plain)
                .scrollDismissesKeyboard(.interactively)
                // The iPad and Mac sidebar is the system's translucent grey, so fading into the plain white of a phone's list
                // drew white bands across its top and bottom.
                .haloTopFade()
                .haloBottomFade()
                .haloGlassColumn(isSidebar)
                .contentMargins(.top, 8, for: .scrollContent)
                .refreshable { await model.refresh() }
                .accessibilityIdentifier("room-list")
                .onAppear { LaunchTrace.note("rows:appear") }
                .onDisappear { LaunchTrace.note("rows:disappear") }
                .overlay {
                    if isLoaded && trimmedQuery.isEmpty && unsplitRows.isEmpty && !showsCollections && model.lowPriorityRows.isEmpty {
                        let filter = model.effectiveFilter
                        EmptyState(
                            icon: "bubble.left.and.bubble.right", title: Self.emptyTitle(filter),
                            message: filter == .all
                                ? String(localized: "Start an encrypted conversation or join with an address.", bundle: .module)
                                : String(localized: "You're only seeing \(filter.title).", bundle: .module),
                            actionTitle: filter == .all
                                ? (onNewChat != nil ? String(localized: "New chat", bundle: .module) : nil)
                                : String(localized: "Show all chats", bundle: .module)
                        ) {
                            if filter == .all { onNewChat?() } else { model.showAllChats() }
                        }
                    }
                }
                .onChange(of: model.isLowPriorityExpanded) { _, isExpanded in
                    // The section ends the list, so its chats open behind the search bar. Without an anchor this scrolls only as
                    // far as needed; three rows at most, so the header stays on screen.
                    guard isExpanded, let row = model.lowPriorityRows.prefix(3).last else { return }
                    HaloMotion.animate(HaloMotion.standard(reduceMotion: reduceMotion)) { proxy.scrollTo(row.id) }
                } }
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                // A search hides the chips, so then the capsule says what the results are narrowed to.
                RoomListHeaderCapsule(
                    model: model, filterShownInList: isSidebar && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .overlay(alignment: .bottom) {
            if let failure = model.actionFailure {
                RoomListFailureBar(model: model, failure: failure)
                    .transition(HaloMotion.slide(from: .bottom, reduceMotion: reduceMotion))
            }
        }
        .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.actionFailure?.id)
        .haloFeedback(.reaction, trigger: feedbackTrigger)
        .onChange(of: model.actionFailure?.id) {
            if let message = model.actionError { AccessibilityNotification.Announcement(message).post() }
        }
        .task { await model.start() }
        .onAppear { Task { await model.refresh() } }
        .onChange(of: model.content, initial: true) { traceContent() }
    }

    /// The collapsible "Low priority" section below the other chats (`m.lowpriority`). Collapsed on every launch; its
    /// chats keep their own indicators but don't count in the app badge, so a quiet dot says when it holds something unread.
    private var lowPrioritySection: some View {
        let isExpanded = model.isLowPriorityExpanded
        let hasUnread = model.lowPriorityRows.contains { $0.hasUnread || $0.display != .none }
        return Section {
            // A row, not the section's `header:`: a section that goes from no rows to some makes the `List` reload and lose its
            // scroll position, so a tap at the end of a long list jumped away from the chats it opened.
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
            .buttonStyle(.haloPressRow)
            .textCase(nil)
            .accessibilityValue(isExpanded ? String(localized: "Expanded", bundle: .module) : String(localized: "Collapsed", bundle: .module))
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("low-priority-section")
            .listRowSeparator(.hidden)
            if isExpanded {
                ForEach(model.lowPriorityRows) { row in joinedRoomRow(row) }
            }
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

    static func rowStatus(_ status: ChatRowStatus) -> RoomRowStatus {
        switch status {
        case .notSent: .notSent
        case .draft: .draft
        case .waitingToSend: .waitingToSend
        case .sending: .sending
        }
    }

    /// What an empty list says: no rooms at all, or nothing matching the chosen filter.
    static func emptyTitle(_ filter: RoomListFilter) -> String {
        switch filter {
        case .all: String(localized: "No chats yet", bundle: .module)
        case .unread: String(localized: "All caught up", bundle: .module)
        case .people: String(localized: "No direct chats", bundle: .module)
        case .rooms: String(localized: "No group chats", bundle: .module)
        case .favourites: String(localized: "No favourites", bundle: .module)
        case .invites: String(localized: "No invitations", bundle: .module)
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

    /// The favourite chats as large faces above the list, on iPad and Mac.
    private func faces(_ rows: [RoomListViewModel.Row]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.xs), count: SidebarFaces.columns), spacing: HaloSpacing.xs) {
            ForEach(rows) { row in
                let isOpen = selectedRoom == row.id
                let unsent = model.status(row)
                Button { onSelect(row.id) } label: {
                    SidebarFace(row: row, isOpen: isOpen, indicator: Self.indicatorStyle(row.display), hasFailed: unsent?.status == .notSent) {
                        AvatarView(name: row.name, ref: row.avatar, size: SidebarFaces.avatarSize, cached: { [model] in model.cachedAvatar($0) }) { [model] in await model.avatarData($0) }
                    }
                }
                .buttonStyle(.haloPress)
                // Not `contextMenu`: the faces share one list row, which would be lifted as a whole.
                .haloContextMenu(cornerRadius: 18) { [rowMenuEntries(row)] }
                .accessibilityLabel(row.name)
                .accessibilityValue(unsent?.text ?? (row.hasUnread ? String(localized: "Unread", bundle: .module) : ""))
                .accessibilityHint(model.previewLine(row) ?? "")
                .accessibilityAddTraits(isOpen ? .isSelected : [])
                .accessibilityIdentifier("sidebar-face-\(row.id.rawValue)")
            }
        }
        // A list row merges what it holds: with a single face the whole row became its button.
        .accessibilityElement(children: .contain)
        .listRowInsets(EdgeInsets(top: HaloSpacing.xs, leading: HaloPaperPanel.inset + HaloSpacing.xs, bottom: HaloSpacing.s, trailing: HaloPaperPanel.inset + HaloSpacing.xs))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private func rowMenu(_ row: RoomListViewModel.Row) -> some View {
        ForEach(rowMenuEntries(row), id: \.title) { entry in
            Button(entry.title, systemImage: entry.symbol ?? "", action: entry.action)
                .accessibilityIdentifier(entry.identifier ?? "")
        }
    }

    /// What a chat's menu offers, the same on its row and on its face.
    private func rowMenuEntries(_ row: RoomListViewModel.Row) -> [HaloMenuEntry] {
        let info = onRoomInfo.map { open in
            HaloMenuEntry(title: String(localized: "Chat info", bundle: .module), symbol: "info.circle") { open(row.id) }
        }
        return [
            info,
            HaloMenuEntry(
                title: row.hasUnread ? String(localized: "Mark as read", bundle: .module) : String(localized: "Mark as unread", bundle: .module),
                symbol: row.hasUnread ? "envelope.open" : "envelope.badge"
            ) {
                feedbackTrigger += 1
                Task {
                    if row.hasUnread { await model.markRead(row.id) } else { await model.markUnread(row.id) }
                }
            },
            HaloMenuEntry(
                title: row.isFavourite ? String(localized: "Unfavourite", bundle: .module) : String(localized: "Favourite", bundle: .module),
                symbol: row.isFavourite ? "star.slash" : "star"
            ) {
                feedbackTrigger += 1
                Task { await model.toggleFavourite(row) }
            },
            HaloMenuEntry(
                title: row.isMuted ? String(localized: "Unmute", bundle: .module) : String(localized: "Mute", bundle: .module),
                symbol: row.isMuted ? "bell" : "bell.slash"
            ) {
                feedbackTrigger += 1
                Task { await model.toggleMute(row) }
            },
            HaloMenuEntry(
                title: row.isLowPriority ? String(localized: "Remove from low priority", bundle: .module) : String(localized: "Low priority", bundle: .module),
                symbol: row.isLowPriority ? "arrow.up.circle" : "arrow.down.circle", identifier: "row-low-priority"
            ) {
                feedbackTrigger += 1
                Task { await model.toggleLowPriority(row) }
            },
        ].compactMap(\.self)
    }

    @ViewBuilder
    private func joinedRoomRow(_ row: RoomListViewModel.Row) -> some View {
        let unsent = model.status(row)
        let content = Button { onSelect(row.id) } label: {
            RoomRow(
                name: row.name,
                preview: unsent?.text ?? model.previewLine(row),
                status: unsent.map { Self.rowStatus($0.status) },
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

        // The chat open beside the sidebar (iPad/Mac). A `List(selection:)` in a `NavigationSplitView` sidebar made the split view
        // reset the detail's stack on every tap, so the highlight and the selected trait are drawn here.
        let isOpen = selectedRoom == row.id
        SidebarRowChrome(isOpen: isOpen, isSidebar: isSidebar) {
            content
        }
            .accessibilityAddTraits(isOpen ? .isSelected : [])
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
                Button {
                    feedbackTrigger += 1
                    Task {
                        if row.hasUnread { await model.markRead(row.id) } else { await model.markUnread(row.id) }
                    }
                } label: {
                    Label(
                        row.hasUnread ? String(localized: "Read", bundle: .module) : String(localized: "Unread", bundle: .module),
                        systemImage: row.hasUnread ? "envelope.open" : "envelope.badge"
                    )
                }
                .tint(row.hasUnread ? HaloColor.accent : HaloColor.attention)
                Button {
                    feedbackTrigger += 1
                    Task { await model.toggleFavourite(row) }
                } label: {
                    Label(row.isFavourite ? String(localized: "Unfavourite", bundle: .module) : String(localized: "Favourite", bundle: .module), systemImage: row.isFavourite ? "star.slash" : "star.fill")
                }
                .tint(HaloColor.warning)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button {
                    feedbackTrigger += 1
                    Task { await model.toggleMute(row) }
                } label: {
                    Label(row.isMuted ? String(localized: "Unmute", bundle: .module) : String(localized: "Mute", bundle: .module), systemImage: row.isMuted ? "bell" : "bell.slash")
                }
                .tint(HaloColor.textSecondary)
            }
            .contextMenu { rowMenu(row) }
    }
}

/// Toolbar filter icon (`line.3.horizontal.decrease.circle`) that opens the room-list filter menu
/// (All, Unread, People, Rooms, Favourites, Invites) with a checkmark on the active filter.
public struct RoomListFilterMenu: View {
    @Bindable private var model: RoomListViewModel

    static let options: [(filter: RoomListFilter, title: String, symbol: String)] = [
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

/// Compact horizontal filter chip strip shown below search on regular-width iPad / Mac sidebars.
private struct RoomListFilterStrip: View {
    @Bindable var model: RoomListViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: HaloSpacing.s) {
                ForEach(RoomListFilterMenu.options, id: \.title) { option in
                    let isSelected = model.filter == option.filter
                    Button {
                        model.filter = option.filter
                    } label: {
                        Text(option.title)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(isSelected ? HaloColor.onAccent : HaloColor.textPrimary)
                            .padding(.horizontal, HaloSpacing.m)
                            .padding(.vertical, 6)
                            .background(
                                isSelected ? HaloColor.accent : HaloColor.paperCard,
                                in: .capsule
                            )
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.haloPress)
                    #if os(iOS)
                    .hoverEffect(.highlight)
                    #endif
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("sidebar-filter-chip-\(option.title)")
                }
            }
            .padding(.horizontal, HaloSpacing.l)
        }
        // Up to the panel's border, so chips scroll out under it; a deeper inset cut them off short of it.
        .listRowInsets(EdgeInsets(top: 0, leading: HaloPaperPanel.inset, bottom: 0, trailing: HaloPaperPanel.inset))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }
}

/// Gives sidebar rows an inset continuous rounded pill selection and subtle pointer hover on regular-width windows.
private struct SidebarRowChrome<Content: View>: View {
    let isOpen: Bool
    let isSidebar: Bool
    @ViewBuilder let content: Content
    @State private var isHovered = false

    var body: some View {
        if isSidebar {
            content
                .padding(.horizontal, HaloSpacing.s)
                .background(
                    isOpen
                        ? HaloColor.paperOwnCard
                        : (isHovered ? HaloColor.paperCard : Color.clear),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .onHover { isHovered = $0 }
                #if os(iOS)
                .hoverEffect(.highlight)
                #endif
                .listRowInsets(EdgeInsets(top: 3, leading: HaloPaperPanel.inset + HaloSpacing.xs, bottom: 3, trailing: HaloPaperPanel.inset + HaloSpacing.xs))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        } else {
            content
                .listRowInsets(RoomListMetrics.rowInsets)
                .listRowSeparator(.hidden)
                .listRowBackground(isOpen ? HaloColor.accent.opacity(0.18) : nil)
        }
    }
}

/// Loads the avatar bytes for a row, then shows `AvatarCircle`. A picture the caller already has (`cached`) is there in the first frame.
public struct AvatarView: View {
    let name: String
    let ref: MediaRef?
    let size: CGFloat
    let showsOuterFrame: Bool
    let inToolbar: Bool
    let cached: (@MainActor (MediaRef) -> Data?)?
    let load: @Sendable (MediaRef) async -> Data?
    @State private var data: Data?

    public init(
        name: String,
        ref: MediaRef?,
        size: CGFloat = 44,
        showsOuterFrame: Bool = false,
        inToolbar: Bool = false,
        cached: (@MainActor (MediaRef) -> Data?)? = nil,
        load: @escaping @Sendable (MediaRef) async -> Data?
    ) {
        self.name = name
        self.ref = ref
        self.size = size
        self.showsOuterFrame = showsOuterFrame
        self.inToolbar = inToolbar
        self.cached = cached
        self.load = load
        _data = State(initialValue: ref.flatMap { cached?($0) })
    }

    public var body: some View {
        AvatarCircle(name: name, imageData: data, size: size, showsOuterFrame: showsOuterFrame, inToolbar: inToolbar)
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
