import CoreSpotlight
import FeatureMedia
import FeatureOnboarding
import FeatureProfile
import FeatureRoomDetails
import FeatureRoomList
import FeatureSearch
import FeatureSettings
import FeatureStickers
import FeatureTimeline
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloPlatform
import SwiftUI
import UIKit

/// Composition root of the app (wiring only).
@main
struct HaloApp: App {
    @State private var shell: AppShell
    @UIApplicationDelegateAdaptor(PushDelegate.self) private var delegate

    init() {
        // iOS may prewarm the process long before the user opens the app; that time isn't a launch.
        LaunchTrace.note("app:init")
        let coldStart = ProcessInfo.processInfo.environment["ActivePrewarm"] == "1" ? nil : HaloSignpost.begin(.coldStart)
        // Not in a view: a background launch (silent push, app refresh) connects no scene, so no view ever appears.
        MainThreadHangs.startIfAsked()
        BackMenuRemoval.install()
        let shell = AppShell()
        _shell = State(initialValue: shell)
        shell.active.coldStart = coldStart
        PushDelegate.onDeviceToken = { token in await shell.deviceTokenReceived(token) }
        SearchProcessingTask.register { await shell.active.processSearchInBackground() }
        PushDelegate.onBackgroundPush = { tag in await shell.refreshForPush(tag: tag) ? .newData : .noData }
        PushDelegate.onNotificationAction = { action, tag in await shell.perform(action, tag: tag) }
        PushDelegate.onNotificationOpen = { target, tag in await shell.openNotification(target, tag: tag) }
    }

    var body: some Scene {
        WindowGroup {
            RootView(root: shell.active, shell: shell)
                .id(shell.activeIdentity)  // another account: its own screens, with its own navigation
        }
        .defaultSize(width: 1180, height: 780)
        .commands { HaloCommands() }
        .backgroundTask(.appRefresh(BackgroundRefreshScheduler.identifier())) { [shell] in
            let root = await shell.active
            BackgroundRefreshScheduler.schedule(interval: root.backgroundRefreshInterval)
            await shell.refreshAllInBackground()
        }
    }
}

struct RootView: View {
    let root: AppRoot
    let shell: AppShell
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    // A launch always shows the chat list (the founder's rule, 2026-11-26): the room or page that was open
    // when the app was last closed is not brought back. Notification taps and links still open their room.
    @State private var router: ChatsRouter
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var compactColumn: NavigationSplitViewColumn = .sidebar
    @State private var searchPresented = false
    @State private var pendingRoomSearch: RoomID?
    @State private var pendingJump: PendingRoomJump?
    @State private var showingQuickSwitcher = false
    /// What the trailing inspector holds on regular-width iPad / Mac (Room info or a side-by-side Thread).
    @State private var inspector: DetailInspectorDestination?
    @State private var inspectorModel: RoomDetailsViewModel?
    @State private var inspectorModelRoom: RoomID?
    @State private var searchModel: MessageSearchViewModel
    @State private var sheets = SheetQueue<RootSheet>()
    @State private var ownName = ""
    @State private var ownAvatar: Data?

    init(root: AppRoot, shell: AppShell) {
        self.root = root
        self.shell = shell
        // The account's own navigation when it was on screen before.
        _router = State(initialValue: root.savedNavigation ?? ChatsRouter(replacesDetail: UIDevice.current.userInterfaceIdiom == .pad))
        _searchModel = State(initialValue: root.makeMessageSearch())
    }

    private struct ShortcutInputs: Equatable {
        let content: RoomListViewModel.Content
        let enabled: Bool
        let auth: AuthViewModel.Screen
    }

    /// The Focus filter narrows the chat list only when the user opted in; otherwise every chat shows.
    private func applyFocusFilter() {
        root.roomList.setFocus(root.preferences.followFocusFilter ? root.focus.chats : nil)
    }

    private func openRequestedChat() {
        guard case .signedIn = root.auth.screen else { return }
        if root.openChat.wantsToday {
            root.openChat.wantsToday = false
            router.openToday()
        }
        guard let room = root.openChat.pending else { return }
        root.openChat.pending = nil
        router.openRoom(room)
    }

    private var colorScheme: ColorScheme? {
        switch root.preferences.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    /// The user's own name and photo for the avatar button; kept as is when they can't be read. The last ones seen are
    /// shown at once from the device (founder: "the user avatar not show instantly"), then refreshed from the server.
    private func refreshOwnProfile() async {
        let user = root.signedInUserID
        if let cached = OwnProfileCache.load(user: user) {
            if ownName.isEmpty, let name = cached.name { ownName = name }
            if ownAvatar == nil { ownAvatar = cached.avatar }
        }
        let profile = root.profileSettings()
        if let name = await profile.loadName() { ownName = name }
        ownAvatar = await profile.loadAvatar()  // nil only when there is none, on the server or, offline, on the device
        _ = await profile.status?.load()  // keeps the status on the device, so the profile page opens with it
    }

    static let filterOptions: [(filter: RoomListFilter, title: String, symbol: String)] = [
        (.all, String(localized: "All"), "tray.full"),
        (.unread, String(localized: "Unread"), "envelope.badge"),
        (.people, String(localized: "People"), "person.2"),
        (.rooms, String(localized: "Rooms"), "bubble.left.and.bubble.right"),
        (.favourites, String(localized: "Favourites"), "star"),
        (.invites, String(localized: "Invites"), "envelope.open"),
    ]

    /// The chat list with its toolbar, search and sheets: the whole screen on iPhone, the sidebar on iPad.
    @ViewBuilder private var roomListRoot: some View {
                    RoomListView(
                        model: root.roomList,
                        searchQuery: searchModel.query,
                        showsRoomMatches: searchModel.filter == .all,
                        selectedRoom: Self.isPad && horizontalSizeClass == .regular ? openRoom : nil,
                        onRoomInfo: { room in
                            if RoomInfoPresentation.style(isPad: Self.isPad, regularWidth: horizontalSizeClass == .regular) == .inspector {
                                router.openRoom(room)
                                inspector = .roomInfo(room)
                            } else {
                                router.openRoomInfo(room)
                            }
                        },
                        collections: Self.collections,
                        showsCollectionsRow: root.preferences.showsCollections,
                        waitingCards: root.waitingCards.count,
                        dueToday: root.dueToday,
                        servicesLastActivity: root.servicesLastActivity,
                        isServicesSelected: Self.isPad && horizontalSizeClass == .regular && router.path.first == .collections,
                        isSidebar: Self.isPad && horizontalSizeClass == .regular,
                        onOpenCollections: { openServices() },
                        onCollection: { router.push(Self.route(for: $0)) },
                        onNewChat: { startNewChat() },
                        onOpenSpace: { router.push(.space($0)) },
                        onSelect: { room in
                            root.beginRoomOpen(chosen: room)
                            // The room's rows are made first, then its screen is pushed with them.
                            root.preparedTimelines.open(room) { router.openRoom(room) }
                        }
                    ) {
                        MessageSearchResultsSection(model: searchModel, onVerify: { sheets.present(.deviceVerification) }) { row in
                            // Beside the list the search stays open, and its keyboard covered the message just jumped to.
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                            if let thread = row.threadRoot {
                                router.openThread(room: row.roomID, rootEvent: thread, focus: row.eventID)
                            } else {
                                router.openRoom(row.roomID, focus: row.eventID)
                            }
                        }
                    }
                    .navigationTitle("")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                    // On iPhone the field waits above the list until it is pulled down (founder 2027-01-01: not at the bottom).
                    .searchable(text: $searchModel.query, isPresented: $searchPresented, placement: Self.isPad ? .automatic : .navigationBarDrawer(displayMode: .automatic), prompt: Self.isPad ? "Search" : "Search chats & messages")  // the iPad sidebar is too narrow for the long prompt at large text sizes
                    .haloSearchHiddenUntilPulled(!Self.isPad)
                    .onSubmit(of: .search) { searchModel.submit() }
                    .task {
                        await searchModel.start()
                        await refreshOwnProfile()
                    }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            // A tap opens Settings; holding lists the accounts.
                            Menu { accountsMenu } label: {
                                AvatarCircle(
                                    name: ownName.isEmpty ? (root.signedInUserID ?? "?") : ownName,
                                    imageData: ownAvatar,
                                    size: 30,
                                    showsOuterFrame: false,
                                    avatarBorderColor: root.recovery.needsRecovery ? HaloColor.warning : nil,
                                    inToolbar: true
                                )
                                .frame(width: 44, height: 44)
                                .contentShape(.circle)
                            } primaryAction: {
                                router.push(.settings)
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .haloGlass(.regular.interactive(), in: .circle)
                            .overlay(alignment: .topTrailing) {
                                // Another account has chats waiting: a dot, not a number, so the active count stays the one shown.
                                if otherAccountsNeedAttention {
                                    Circle()
                                        .fill(HaloColor.accent)
                                        .frame(width: 10, height: 10)
                                        .overlay {
                                            Circle().strokeBorder(HaloColor.bgPrimary, lineWidth: 2)
                                        }
                                        .accessibilityHidden(true)
                                }
                            }
                            .accessibilityLabel("Settings")
                            .accessibilityAction(named: Text("Accounts")) { shell.refreshRegistry(); sheets.present(.accounts) }
                            .accessibilityValue(settingsAvatarAccessibilityValue)
                            .accessibilityIdentifier("settings")
                        }
                        .sharedBackgroundVisibility(.hidden)
                        ToolbarItemGroup(placement: .topBarTrailing) {
                            moreMenu
                        }
                    }
                    .onChange(of: root.roomList.content, initial: true) {
                        guard case .loaded = root.roomList.content else { return }
                        root.coldStart?.end()
                        root.coldStart = nil
                    }
                    .onChange(of: router.path, initial: true) { _, new in
                        // A room on screen isn't prepared again behind it.
                        root.coveredTimelines.screensChanged(Set(new))
                        root.preparedTimelines.screensChanged(Set(new.compactMap { if case .room(let room, _) = $0 { room } else { nil } }))
                    }
                    .onChange(of: router.path) { old, new in
                        root.search.noteActivity()
                        if new.count > old.count || Self.isPad, case .room(let room, _) = new.last, new.last != old.last {
                            // A tap on a chat-list row began timing at the tap (`onSelect`); any other way in begins here.
                            if root.roomChosen == room { root.roomChosen = nil } else { root.beginRoomOpen() }
                        }
                    }
    }

    /// iPad / Mac: the chat list as a sidebar and the router's path as the detail; narrow windows collapse to one column.
    private var splitShell: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
            roomListRoot
                .background {
                    // The system draws the sidebar in glass, which is grey over a white page. A white column covers it,
                    // except beside a chat with a picture: there the glass lets the picture through.
                    if isPaper && !showsPicture { HaloPaperSidebar().ignoresSafeArea() }
                }
                .navigationSplitViewColumnWidth(
                    min: HaloLayout.sidebarMinWidth,
                    ideal: HaloLayout.sidebarIdealWidth,
                    max: HaloLayout.sidebarMaxWidth
                )
        } detail: {
            // The inspector hangs on the stack, not on a pushed room screen: presented from inside a destination it tore the
            // stack's content down ("Select a chat") while the router's path still held the room.
            NavigationStack(path: $router.path) {
                EmptyDetailCanvas(
                    onQuickSwitcher: { showingQuickSwitcher = true },
                    onNewChat: { startNewChat() },
                    onSavedMessages: { Task { await openSavedMessages() } },
                    onServices: { openServices() }
                )
                .navigationDestination(for: ChatsRoute.self) { route in
                    destination(for: route)
                }
            }
        }
        // Over the split view, not in its detail column: there the card's own navigation took the place of the chat's.
        .overlay(alignment: .topTrailing) { infoCard }
        .animation(HaloMotion.standard(reduceMotion: HaloMotion.systemReduceMotion), value: infoRoom)
        // Set on the split view: pages pushed in its detail column don't get what is set on the stack inside it.
        .environment(\.haloPaper, isPaper)
        .environment(\.haloTrailingCardWidth, infoRoom == nil ? 0 : InfoCardLayout.width + InfoCardLayout.margin)
        .inspector(isPresented: Binding(
            get: { if case .thread = inspector { true } else { false } },
            set: { if !$0, case .thread = inspector { inspector = nil } }
        )) {
            switch inspector {
            case .thread(let room, let rootEvent, let focus):
                ThreadScreen(
                    root: root,
                    room: room,
                    rootEvent: rootEvent,
                    jumpTo: focus,
                    onSwitchToInfo: { inspector = .roomInfo(room) },
                    onClose: { inspector = nil }
                )
                .id(inspector)
                .inspectorColumnWidth(min: 320, ideal: 370, max: 460)
            case .roomInfo, .roomDashboard, nil:
                EmptyView()
            }
        }
        .onChange(of: router.path, initial: true) { compactColumn = router.path.isEmpty ? .sidebar : .detail }
        .onChange(of: router.path) { _, new in
            // The inspector follows the room on screen (info follows; threads close on room switch).
            inspector = DetailInspectorPolicy.updated(inspector, for: new)
        }
        .onChange(of: inspector) { _, next in
            switch next {
            case .roomInfo(let room), .roomDashboard(let room):
                if inspectorModelRoom != room || inspectorModel == nil {
                    inspectorModelRoom = room
                    inspectorModel = root.makeRoomDetails(room: room)
                }
            case .thread, nil:
                inspectorModelRoom = nil
                inspectorModel = nil
            }
        }
    }

    private var isPaper: Bool { Self.isPad && horizontalSizeClass == .regular }

    /// The chat on screen has a background picture, which then runs behind the whole window.
    private var showsPicture: Bool {
        guard case .room(let room, _) = router.path.last else { return false }
        return root.roomBackgrounds.backdrop(for: room) != nil
    }

    /// The chat whose info card is open; `nil` when it is closed or a thread stands in its place.
    private var infoRoom: RoomID? {
        switch inspector {
        case .roomInfo(let room), .roomDashboard(let room): room
        case .thread, nil: nil
        }
    }

    /// Chat info as a card that floats under the chat's picture button, over the page instead of beside it.
    @ViewBuilder private var infoCard: some View {
        if let room = infoRoom, let model = inspectorModel {
            roomInfoInspector(model, room: room, tab: inspector == .roomDashboard(room) ? .dashboard : .info)
                .haloGlassColumn()
                // The room as well as the destination: when the chat changes under an open card, its new model arrives one update
                // after the new destination, and a page keeps the model it was made with.
                .id([AnyHashable(inspector), AnyHashable(inspectorModelRoom)])
                .haloInfoCard(overPicture: showsPicture)
                .frame(width: InfoCardLayout.width)
                .frame(maxHeight: InfoCardLayout.maxHeight)
                .padding(.top, InfoCardLayout.top)
                .padding(.trailing, InfoCardLayout.margin)
                .padding(.bottom, InfoCardLayout.bottom)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
        }
    }

    private func roomInfoInspector(_ model: RoomDetailsViewModel, room: RoomID, tab: RoomDetailsTab) -> some View {
        NavigationStack {
            RoomDetailsView(
                model: model,
                dashboard: root.roomDashboard(for: room),
                tab: tab,
                profileSheet: { member, dismissProfile in
                    root.makeUserProfile(member: member, in: room, onOpenRoom: { target in
                        dismissProfile()
                        openOrPreviewRoom(target)
                    }).map { AnyView(UserProfileView(model: $0)) }
                },
                onOpenSuccessor: { openOrPreviewRoom($0) },
                onSearchInRoom: { pendingRoomSearch = room },
                onOpenBadges: { router.push(.roomBadges(room)) },
                onOpenThreads: { router.push(.roomThreads(room)) },
                onShowInChat: { showInChat(room, $0) },
                onLeft: { inspector = nil; router.removeRoom(room) }
            )
        }
    }

    private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// What "Services" offers. Points: debug builds only until founder legal sign-off on wallet copy (`docs/coin/LEGAL_COPY_DRAFT.md`).
    private static var collections: [RoomCollection] {
        #if DEBUG
        RoomCollection.allCases
        #else
        RoomCollection.allCases.filter { $0 != .points }
        #endif
    }

    private static func route(for collection: RoomCollection) -> ChatsRoute {
        switch collection {
        case .today: .today
        case .mediaGallery: .globalMediaGallery
        case .daylog: .lifeShare
        case .cards: .cards
        case .todos: .todos
        case .expenses: .expenses
        case .badges: .badgeCollection
        case .points: .coin
        }
    }

    /// The room on screen (the last room on the path), `nil` on the chat list or a top-level destination.
    private var openRoom: RoomID? {
        for route in router.path.reversed() { if case .room(let room, _) = route { return room } }
        return nil
    }

    private var visibleJoinedRows: [RoomListViewModel.Row] {
        guard case .loaded(_, let rows) = root.roomList.content else { return [] }
        return rows.filter { !$0.isInvite }
    }

    private func currentRoomRow(_ room: RoomID) -> RoomListViewModel.Row? {
        if let row = visibleJoinedRows.first(where: { $0.id == room }) { return row }
        return root.roomList.lowPriorityRows.first(where: { $0.id == room })
    }

    private var quickSwitcherItems: [QuickSwitcherView.Item] {
        var items: [QuickSwitcherView.Item] = []
        for row in root.roomList.allJoinedRows {
            let subtitle = row.preview ?? String(localized: "Conversation")
            items.append(QuickSwitcherView.Item(
                id: "room-\(row.id.rawValue)",
                title: row.name,
                subtitle: subtitle,
                symbol: row.isFavourite ? "star.fill" : "bubble.left.and.bubble.right",
                badge: row.hasUnread ? String(localized: "Unread") : String(localized: "Chat"),
                action: { router.openRoom(row.id) }
            ))
        }
        items.append(QuickSwitcherView.Item(
            id: "action-saved-messages",
            title: String(localized: "Saved Messages"),
            subtitle: String(localized: "Private encrypted notes"),
            symbol: "bookmark.fill",
            badge: String(localized: "Shortcut"),
            action: { Task { await openSavedMessages() } }
        ))
        items.append(QuickSwitcherView.Item(
            id: "route-services",
            title: String(localized: "Services"),
            subtitle: String(localized: "Media Gallery, Daylog, Cards & Lists"),
            symbol: "sparkles.rectangle.stack.fill",
            badge: String(localized: "Hub"),
            action: { openServices() }
        ))
        for collection in Self.collections {
            items.append(QuickSwitcherView.Item(
                id: "service-\(collection.rawValue)",
                title: collection.title,
                subtitle: collection.detail,
                symbol: collection.symbol,
                badge: String(localized: "Service"),
                action: { router.push(Self.route(for: collection)) }
            ))
        }
        items.append(QuickSwitcherView.Item(
            id: "route-settings",
            title: String(localized: "Settings"),
            subtitle: String(localized: "Notifications, appearance, security & storage"),
            symbol: "gearshape.fill",
            badge: String(localized: "App"),
            action: { router.push(.settings) }
        ))
        return items
    }

    /// The hardware-keyboard actions of this window: the app's command set calls them through a focused scene value, so
    /// they work wherever the focus is, and ⌘F / ⌘I address the open chat when there is one.
    private var shortcutActions: ShortcutActions {
        ShortcutActions(
            hasOpenRoom: openRoom != nil,
            quickSwitcher: { showingQuickSwitcher = true },
            newChat: { startNewChat() },
            openSettings: { router.push(.settings) },
            search: {
                if let room = openRoom { pendingRoomSearch = room } else { searchPresented = true }
            },
            globalSearch: {
                columnVisibility = .all
                searchPresented = true
            },
            toggleRoomInfo: {
                guard let room = openRoom else { return }
                switch RoomInfoPresentation.style(isPad: Self.isPad, regularWidth: horizontalSizeClass == .regular) {
                case .inspector: inspector = inspector == .roomInfo(room) || inspector == .roomDashboard(room) ? nil : .roomInfo(room)
                case .page: router.openRoomInfo(room)
                }
            },
            toggleSidebar: {
                HaloMotion.animate(HaloMotion.standard(reduceMotion: HaloMotion.systemReduceMotion)) {
                    columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
                }
            },
            selectAdjacentRoom: { delta in
                let ids = visibleJoinedRows.map(\.id)
                if let target = RoomNavigationPolicy.adjacentRoom(in: ids, current: openRoom, delta: delta) {
                    router.openRoom(target)
                }
            },
            selectAdjacentUnread: { delta in
                let unreadIDs = visibleJoinedRows.filter { $0.hasUnread || $0.display != .none }.map(\.id)
                if let target = RoomNavigationPolicy.adjacentRoom(in: unreadIDs, current: openRoom, delta: delta) {
                    router.openRoom(target)
                }
            },
            toggleCurrentRead: {
                guard let room = openRoom, let row = currentRoomRow(room) else { return }
                Task {
                    if row.hasUnread { await root.roomList.markRead(room) } else { await root.roomList.markUnread(room) }
                }
            },
            toggleCurrentMute: {
                guard let room = openRoom, let row = currentRoomRow(room) else { return }
                Task { await root.roomList.toggleMute(row) }
            },
            setFilter: { root.roomList.filter = $0 }
        )
    }

    var body: some View {
        Group {
            switch root.auth.screen {
            case .signedIn:
                // Built once, behind the launch background, and uncovered in the frame its rows are there (no animation).
                Group {
                    if Self.isPad {
                        splitShell
                    } else {
                        NavigationStack(path: $router.path) {
                            roomListRoot
                                .navigationDestination(for: ChatsRoute.self) { route in
                                    destination(for: route)
                                }
                        }
                    }
                }
                .focusedSceneValue(\.haloShortcuts, root.appLock.isLocked ? nil : shortcutActions)
                .accessibilityHidden(root.roomList.holdsLaunchCover)
                .overlay {
                    if root.roomList.holdsLaunchCover { HaloColor.bgPrimary.ignoresSafeArea() }
                }
                .onChange(of: root.roomList.holdsLaunchCover, initial: true) {
                    LaunchTrace.note(root.roomList.holdsLaunchCover ? "cover:on" : "cover:off")
                }
            case .launching:
                // Restoring a stored session takes a fraction of a second: show the plain background the system launch
                // screen showed, not the sign-in logo (founder: "i can see the blue chat icon during the animation").
                HaloColor.bgPrimary.ignoresSafeArea()
            default:
                SignInView(model: root.auth)
            }
        }
        .modifier(AppLockModifier(root: root))
        .task {
            PushDelegate.onNotificationTap = { open($0) }
            if let target = shell.takePendingOpen() { open(target) }
            root.shareHandoff.onSent = { room in router.openRoom(room) }
            await root.begin()
        }
        .environment(\.haloBubbleTheme, root.preferences.messageColors)
        .preferredColorScheme(colorScheme)
        // Focus filter, only while Settings → Follow Focus filters is on (default off).
        .onChange(of: root.focus.chats, initial: true) { applyFocusFilter() }
        .onChange(of: root.preferences.followFocusFilter) { applyFocusFilter() }
        .onChange(of: root.openChat.pending, initial: true) { openRequestedChat() }
        .onChange(of: root.openChat.wantsToday, initial: true) { openRequestedChat() }
        // The avatar button's cached name and photo: shown on the first frame once signed in, forgotten on sign-out.
        .onChange(of: root.recovery.needsRecovery, initial: true) { LaunchTrace.note("own:border=\(root.recovery.needsRecovery)") }
        .onChange(of: ownName, initial: true) { LaunchTrace.note("own:name=\(ownName.isEmpty ? "empty" : "set")") }
        .onChange(of: ownAvatar, initial: true) { LaunchTrace.note("own:avatar=\(ownAvatar == nil ? "nil" : "set")") }
        .onChange(of: root.auth.screen, initial: true) {
            if LaunchTrace.isEnabled {
                switch root.auth.screen {
                case .signedIn: LaunchTrace.note("root:signedIn")
                case .launching: LaunchTrace.note("root:launching")
                default: LaunchTrace.note("root:other")
                }
            }
            switch root.auth.screen {
            case .signedIn:
                if ownAvatar == nil, ownName.isEmpty, let cached = OwnProfileCache.load(user: root.signedInUserID) {
                    ownName = cached.name ?? ""
                    ownAvatar = cached.avatar
                }
            case .server, .credentials:
                root.coldStart = nil  // the account's cached profile goes with its folder when it is erased
                ownName = ""
                ownAvatar = nil
            default:
                break
            }
        }
        #if DEBUG
        .overlay(alignment: .topLeading) {
            if LaunchTrace.isEnabled {
                LaunchTraceView().frame(width: 1, height: 1).allowsHitTesting(false)
            }
        }
        #endif
        .onChange(of: root.auth.screen) { openRequestedChat() }
        // Siri, Shortcuts and Spotlight: open a chat by name; chat names are offered only while the setting is on.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String
            if let room = HaloSpotlight.roomID(fromIdentifier: identifier) { root.openChat.request(room) }
        }
        .task(id: ShortcutInputs(content: root.roomList.content, enabled: root.preferences.chatsInSystemSearch, auth: root.auth.screen)) {
            var enabled = root.preferences.chatsInSystemSearch
            if case .signedIn = root.auth.screen {} else { enabled = false }
            await root.chatShortcuts.update(rooms: await root.roomCoordinator.rooms, enabled: enabled)
        }
        // The media viewers' Save button: the Photos code is in HaloPlatform.
        .environment(\.saveToPhotos, SaveToPhotosAction { url, kind in
            switch await SystemPhotoLibrary.save(fileURL: url, kind: kind == .photo ? .photo : .video) {
            case .saved: .saved
            case .notAllowed: .notAllowed
            case .failed: .failed
            }
        })
        // The Gallery tab's own grid reads the library through HaloPlatform.
        .environment(\.photoLibrary, .system)
        // "Verify" and "Enter key" on an unreadable message. A finished or failed attempt is cleared first: the screen would
        // open on its result, without a way to enter the key.
        .environment(\.unlockMessages) { _ in
            Task {
                await root.recovery.clearFinishedVerification()
                sheets.present(.deviceVerification)
            }
        }
        .modifier(MatrixLinksModifier(
            root: root,
            openRoom: { openRoom($0, at: $1) },
            previewRoom: { address, event in sheets.present(.roomPreview(root.makeRoomPreview(address: address, focusEvent: event))) }))
        .onChange(of: router) { _, new in root.savedNavigation = new }  // kept while another account is on screen
        .modifier(RootSheetsModifier(root: root, shell: shell, sheets: $sheets, openRoom: { openRoom($0, at: $1) }, openOrPreviewRoom: { openOrPreviewRoom($0) }))
        .sheet(isPresented: $showingQuickSwitcher) {
            QuickSwitcherView(items: quickSwitcherItems)
        }
        .modifier(SceneLifecycleModifier(root: root, shell: shell))
        .modifier(TodayWidgetModifier(root: root))
        .modifier(NotificationAvatarModifier(root: root))
    }

    private func startNewChat() {
        sheets.present(.newChat(root.makeNewChat(
            onCreated: { room in
                sheets.close(.newChat)
                router.openRoom(room)
            },
            onPreviewRoom: { address in
                sheets.close(.newChat)
                sheets.present(.roomPreview(root.makeRoomPreview(address: address)))
            }
        )))
    }

    /// Opens (creating once) the private Saved Messages room straight from the menu.
    private func openSavedMessages() async {
        let model = root.makeNewChat { room in router.openRoom(room) }
        await model.openSavedMessages()
    }

    /// Holding the avatar: the other accounts to switch to, adding one, and the full list.
    @ViewBuilder
    private var accountsMenu: some View {
        ForEach(shell.registry.profiles.filter { $0.id != shell.registry.activeID }, id: \.id) { profile in
            Button {
                Task { await shell.switchTo(profile.id) }
            } label: {
                Label(OwnProfileCache.load(user: profile.id.rawValue)?.name ?? profile.displayName ?? profile.id.rawValue, systemImage: "person.crop.circle")
            }
        }
        Button("Add Account", systemImage: "plus.circle") { shell.beginAddAccount() }
        Button("Accounts…", systemImage: "person.2") { shell.refreshRegistry(); sheets.present(.accounts) }
    }

    /// Whether an account other than the one on screen has chats needing attention.
    private var otherAccountsNeedAttention: Bool {
        shell.registry.profiles.contains { profile in
            profile.id != shell.registry.activeID
                && root.attentionCache.attentionCount(account: AccountHash.of(profile.id)) > 0
        }
    }

    private var settingsAvatarAccessibilityValue: String {
        var parts: [String] = []
        if root.recovery.needsRecovery { parts.append(String(localized: "Verification needed")) }
        if otherAccountsNeedAttention { parts.append(String(localized: "Other accounts have unread messages")) }
        return parts.joined(separator: ", ")
    }

    private var moreMenu: some View {
        Menu {
            Section("Filter") {
                ForEach(Self.filterOptions, id: \.title) { option in
                    Button {
                        root.roomList.filter = option.filter
                    } label: {
                        if root.roomList.filter == option.filter {
                            Label(option.title, systemImage: "checkmark")
                        } else {
                            Label(option.title, systemImage: option.symbol)
                        }
                    }
                    .accessibilityIdentifier("filter-\(option.title)")
                }
            }
            Section {
                Button {
                    Task { await root.roomList.markAllRead() }
                } label: {
                    Label("Mark all read", systemImage: "checkmark.circle")
                }
                .disabled(!root.roomList.hasUnreadChats || root.roomList.isMarkingAllRead)
                .accessibilityIdentifier("mark-all-read")
            }
            Section {
                Button { startNewChat() } label: {
                    Label("New chat", systemImage: "square.and.pencil")
                }
                .accessibilityIdentifier("compose-chat")
                Button {
                    sheets.present(.createSpace(root.makeCreateSpace { spaceID in
                        sheets.close(.createSpace)
                        Task {
                            await root.roomList.refreshSpaces()
                            router.push(.space(spaceID))
                        }
                    }))
                } label: {
                    Label("New space", systemImage: "square.grid.2x2")
                }
                .accessibilityIdentifier("compose-space")
                // Media Gallery, Daylog, Cards, Badges and Points are behind the "Services" row in the chat list.
                Button {
                    Task { await openSavedMessages() }
                } label: {
                    Label("Saved Messages", systemImage: "bookmark")
                }
                .accessibilityIdentifier("savedMessages")
                Button {
                    sheets.present(.inactiveRooms)
                } label: {
                    Label("Left & Pending Chats", systemImage: "tray")
                }
                .accessibilityIdentifier("more-inactive-rooms")
            }
        } label: {
            Image(systemName: root.roomList.filter == .all ? "ellipsis.circle" : "ellipsis.circle.fill")
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("more-menu")
    }

    private func openServices() {
        root.preferences.lastOpenedServicesAt = Date()
        router.push(.collections)
    }

    /// Goes to a message of `room` from its details: in the chat under them, or in a chat opened for it.
    private func showInChat(_ room: RoomID, _ event: EventID) {
        router.closeRoomInfo(room)
        openRoom(room, at: event)
    }

    /// Opens `room`, at `event` if given. The chat that is already on screen keeps its timeline when its route changes, so it
    /// is asked to go there instead.
    private func openRoom(_ room: RoomID, at event: EventID?, isNew: Bool = false) {
        let isOpen = if case .room(room, _) = router.path.last { true } else { false }
        // A new screen gets its message from the route, but not that it may still be on its way.
        if let event, isOpen || isNew { pendingJump = PendingRoomJump(room: room, event: event, isNew: isNew) }
        if !isOpen { router.openRoom(room, focus: event) }
    }

    private func open(_ target: NotificationTarget) {
        if let thread = target.thread {
            router.openThread(room: target.room, rootEvent: thread, focus: target.event)
        } else {
            openRoom(target.room, at: target.event, isNew: true)
        }
    }

    /// Opens `room` directly when already joined, or opens `RoomPreviewSheet` (public, knock, invite-only, banned).
    private func openOrPreviewRoom(_ room: RoomID) {
        Task {
            let joined = await root.roomCoordinator.rooms.contains { $0.id == room && $0.membership == .joined }
            if joined {
                router.openRoom(room)
            } else {
                sheets.present(.roomPreview(root.makeRoomPreview(address: room.rawValue)))
            }
        }
    }

    @ViewBuilder
    private func destination(for route: ChatsRoute) -> some View {
        switch route {
        case .room(let room, let focus):
            TimelineScreen(
                root: root,
                room: room,
                jumpTo: focus,
                pendingRoomSearch: $pendingRoomSearch,
                pendingJump: $pendingJump,
                inspector: $inspector,
                openRoom: { openOrPreviewRoom($0) },
                openRoomInfo: { router.openRoomInfo(room) },
                openDashboard: { router.openRoomInfo(room, dashboard: true) },
                openThread: { router.openThread(room: room, rootEvent: $0) },
                openThreadMessage: { router.openThread(room: room, rootEvent: $0, focus: $1) },
                openCards: { router.push(.cards) },
                openWallet: { ledger, seq in router.push(.coinLedger(ledger, seq: seq)) },
                openBadges: { router.push(.roomBadges(room)) },
                onRoomClosed: { router.removeRoom(room) },
                isCovered: router.path.last != route && router.path.contains(route),
                staysOpen: { root.coveredTimelines.cover($0, for: route) }
            )
            // On iPad another chat replaces the room in place, and a screen keeps its `@State` view models while its identity
            // stands: without this the detail kept showing the first chat.
            .id(room)
        case .roomInfo(let room), .roomDashboard(let room):
            RoomDetailsScreen(
                root: root,
                room: room,
                tab: route == .roomDashboard(room) ? .dashboard : .info,
                openRoom: { openOrPreviewRoom($0) },
                onSearchInRoom: {
                    router.closeRoomInfo(room)
                    pendingRoomSearch = room
                },
                onOpenBadges: { router.push(.roomBadges(room)) },
                onOpenThreads: { router.push(.roomThreads(room)) },
                onShowInChat: { showInChat(room, $0) },
                onLeft: { router.removeRoom(room) }
            )
        case .roomBadges(let room):
            HaloBadgeScreen(root: root, room: room)
        case .roomThreads(let room):
            RoomThreadsView(model: root.makeRoomThreads(room: room)) { router.openThread(room: room, rootEvent: $0) }
        case .space(let spaceID):
            SpaceHomeView(
                model: root.makeSpaceHome(spaceID: spaceID),
                onOpenRoom: { openOrPreviewRoom($0) },
                onPreviewRoom: { address in sheets.present(.roomPreview(root.makeRoomPreview(address: address))) },
                onOpenSubSpace: { router.push(.space($0)) },
                onLeft: {
                    router.removeRoom(spaceID)
                    Task { await root.roomList.refreshSpaces() }
                }
            )
            .id(route)
        case .thread(let room, let rootEvent, let focus):
            ThreadScreen(root: root, room: room, rootEvent: rootEvent, jumpTo: focus)
                .id(route)
        case .settings:
            SettingsView(config: root.makeSettingsConfiguration(
                onOpenStickers: { router.push(.stickerLibrary) },
                onOpenAccounts: {
                    shell.refreshRegistry()
                    sheets.present(.accounts)
                }
            ))
        case .stickerLibrary:
            StickerLibraryView(model: root.makeStickerLibrary())
        case .collections:
            RoomCollectionsView(collections: Self.collections, waitingCards: root.waitingCards.count, dueToday: root.dueToday) { router.push(Self.route(for: $0)) }
        case .globalMediaGallery:
            GlobalMediaGalleryScreen(root: root) { room, event in
                router.openRoom(room, focus: event)
            }
        case .lifeShare:
            LifeShareScreen(root: root)
        case .cards:
            CardsScreen(root: root) { room, event in router.openRoom(room, focus: event) }
        case .today:
            TodayScreen(root: root) { destination in
                switch destination {
                case .message(let room, let event, let thread?): router.openThread(room: room, rootEvent: thread, focus: event)
                case .message(let room, let event, nil): router.openRoom(room, focus: event)
                case .chat(let room): router.openRoom(room)
                case .cards: router.push(.cards)
                }
            }
            .id(route)
        case .todos:
            ListsScreen(root: root, kind: .todos) { room, event in router.openRoom(room, focus: event) }
                .id(route)
        case .expenses:
            ListsScreen(root: root, kind: .expenses) { room, event in router.openRoom(room, focus: event) }
                .id(route)
        case .badgeCollection:
            HaloBadgeCollectionScreen(root: root) { router.push(.roomBadges($0)) }
        case .coin:
            CoinScreen(root: root)
        case .coinLedger(let ledger, let seq):
            CoinScreen(root: root, focus: (ledger, seq))
        }
    }
}
