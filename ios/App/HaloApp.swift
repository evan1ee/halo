import CoreSpotlight
import FeatureBotActivity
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
import HaloPersistence
import SwiftUI
import UIKit
import UserNotifications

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
        let shell = AppShell()
        _shell = State(initialValue: shell)
        shell.active.coldStart = coldStart
        PushDelegate.onDeviceToken = { token in await shell.deviceTokenReceived(token) }
        SearchProcessingTask.register { await shell.active.processSearchInBackground() }
        PushDelegate.onBackgroundPush = { tag in await shell.refreshForPush(tag: tag) ? .newData : .noData }
        PushDelegate.onNotificationAction = { action, tag in await shell.perform(action, tag: tag) }
        PushDelegate.onNotificationOpen = { room, event, tag in await shell.openNotification(room: room, event: event, tag: tag) }
    }

    var body: some Scene {
        WindowGroup {
            RootView(root: shell.active, shell: shell)
                .id(shell.activeIdentity)  // another account: its own screens, with its own navigation
        }
        .commands { HaloCommands() }
        .backgroundTask(.appRefresh(BackgroundRefreshScheduler.identifier())) { [shell] in
            let root = await shell.active
            BackgroundRefreshScheduler.schedule(interval: root.backgroundRefreshInterval)
            await shell.refreshAllInBackground()
        }
    }
}

/// What the keyboard shortcuts call in the front window. Set by `RootView` as a focused scene value.
struct ShortcutActions {
    var hasOpenRoom: Bool
    var newChat: @MainActor () -> Void
    var openSettings: @MainActor () -> Void
    /// ⌘F: the open chat's search, or the chat list's when no chat is open.
    var search: @MainActor () -> Void
    /// ⌘I: Room info of the open chat (the inspector on a regular-width iPad, a page elsewhere).
    var toggleRoomInfo: @MainActor () -> Void
    var setFilter: @MainActor (RoomListFilter) -> Void
}

private struct ShortcutActionsKey: FocusedValueKey { typealias Value = ShortcutActions }

extension FocusedValues {
    var haloShortcuts: ShortcutActions? {
        get { self[ShortcutActionsKey.self] }
        set { self[ShortcutActionsKey.self] = newValue }
    }
}

/// Every keyboard shortcut of the app, in one command set: ⌘N new chat, ⌘, Settings, ⌘F search, ⌘I Room info, ⌘1–⌘6
/// the chat-list filters. Shortcuts on views only fire in the focused column or while a menu is open.
private struct HaloCommands: Commands {
    @FocusedValue(\.haloShortcuts) private var actions

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New chat") { actions?.newChat() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(actions == nil)
            Button("Search") { actions?.search() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(actions == nil)
            Button("Room info") { actions?.toggleRoomInfo() }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(actions == nil)
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings") { actions?.openSettings() }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(actions == nil)
        }
        CommandMenu(String(localized: "Filter")) {
            ForEach(Array(RootView.filterOptions.enumerated()), id: \.element.title) { index, option in
                Button(option.title) { actions?.setFilter(option.filter) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    .disabled(actions == nil)
            }
        }
    }
}

private struct RootView: View {
    let root: AppRoot
    let shell: AppShell
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    // A launch always shows the chat list (the founder's rule, 2026-11-26): the room or page that was open
    // when the app was last closed is not brought back. Notification taps and links still open their room.
    @State private var router: ChatsRouter
    @State private var compactColumn: NavigationSplitViewColumn = .sidebar
    @State private var searchPresented = false
    @State private var pendingRoomSearch: RoomID?
    /// The room whose info is docked as the trailing inspector on iPad; `inspectorModel` is its view model.
    @State private var inspectorRoom: RoomID?
    @State private var inspectorModel: RoomDetailsViewModel?
    @State private var searchModel: MessageSearchViewModel
    @State private var newChat: NewChatViewModel?
    @State private var roomPreview: RoomPreviewViewModel?
    @State private var showingInactiveRooms = false
    @State private var showingNotificationPriming = false
    @State private var showingWhatsNew = false
    @State private var ownName = ""
    @State private var ownAvatar: Data?
    /// The account switcher, opened by holding the avatar.
    @State private var showingAccounts = false
    @State private var privacyCover = false
    /// App Lock's cover in a window of its own, so an open sheet can't stay readable above it.
    @State private var lockWindow = AppLockWindowPresenter()
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @AppStorage("halo.onboarding.notificationPrimingShown") private var notificationPrimingShown = false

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

    private var matrixLinkTitle: String {
        switch root.matrixLinks.prompt {
        case .join: String(localized: "Join this room?")
        case .startChat: String(localized: "Start a chat?")
        case nil: ""
        }
    }

    private func matrixLinkAction(_ prompt: MatrixLinkCoordinator.Prompt) -> String {
        switch prompt {
        case .join: String(localized: "Join")
        case .startChat: String(localized: "Start chat")
        }
    }

    private func matrixLinkMessage(_ prompt: MatrixLinkCoordinator.Prompt) -> String {
        switch prompt {
        case .join(let address, _): String(localized: "A link wants you to join \(address). Only join rooms you trust.")
        case .startChat(let user): String(localized: "A link wants you to chat with \(user.rawValue). They get an invitation if you haven't talked before.")
        }
    }

    private func openRequestedChat() {
        guard case .signedIn = root.auth.screen, let room = root.openChat.pending else { return }
        root.openChat.pending = nil
        router.openRoom(room)
    }

    /// The joined chats the share sheet offers.
    private var shareTargets: [ShareTargetPickerView.Target] {
        guard case .loaded(_, let rows) = root.roomList.content else { return [] }
        return rows.filter { !$0.isInvite }.map { ShareTargetPickerView.Target(id: $0.id, name: $0.name) }
    }

    /// What App Lock puts over Halo now: the lock screen while locked; with App Lock on, the app switcher's cover while leaving.
    private var appLockCover: AppLockCover {
        // Unlock shows only after the device's own check ended without opening Halo, and only in front: not behind Face ID's
        // panel, not in the app switcher's picture (which is taken once Halo is no longer active).
        if root.appLock.isLocked {
            return .locked(message: root.appLock.message, showsUnlock: root.appLock.offersUnlock && scenePhase == .active)
        }
        return root.appLock.isEnabled && privacyCover ? .privacy : .none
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
        if let avatar = await profile.loadAvatar() { ownAvatar = avatar }
        OwnProfileCache.save(.init(user: user, name: ownName.isEmpty ? nil : ownName, avatar: ownAvatar))
    }


    fileprivate static let filterOptions: [(filter: RoomListFilter, title: String, symbol: String)] = [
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
                        onRoomInfo: { router.openRoomInfo($0) },
                        collections: Self.collections,
                        showsCollectionsRow: root.preferences.showsCollections,
                        waitingCards: root.waitingCards.count,
                        onOpenCollections: { router.push(.collections) },
                        onCollection: { router.push(Self.route(for: $0)) },
                        onSelect: { room in
                            root.beginRoomOpen(chosen: room)
                            // The room's rows are made first, then its screen is pushed with them.
                            root.preparedTimelines.open(room) { router.openRoom(room) }
                        }
                    ) {
                        MessageSearchResultsSection(model: searchModel, onVerify: { router.push(.settings) }) { row in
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
                    .searchable(text: $searchModel.query, isPresented: $searchPresented, prompt: Self.isPad ? "Search" : "Search chats & messages")  // the iPad sidebar is too narrow for the long prompt at large text sizes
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
                                    avatarBorderColor: root.recovery.needsRecovery ? HaloColor.warning : nil
                                )
                                .frame(width: 44, height: 44)
                                .contentShape(.circle)
                            } primaryAction: {
                                router.push(.settings)
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .glassEffect(.regular.interactive(), in: .circle)
                            .overlay(alignment: .topTrailing) {
                                // Another account has chats waiting: a dot, not a number, so the active count stays the one shown.
                                if otherAccountsNeedAttention {
                                    Circle().fill(HaloColor.accent).frame(width: 10, height: 10).accessibilityHidden(true)
                                }
                            }
                            .accessibilityLabel("Settings")
                            .accessibilityAction(named: Text("Accounts")) { shell.refreshRegistry(); showingAccounts = true }
                            .accessibilityValue(root.recovery.needsRecovery ? "Verification needed" : "")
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
                    .onChange(of: root.roomList.content) {
                        Task { await root.scanBotRooms() }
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
                    .sheet(item: $newChat) { NewChatView(model: $0) }
    }

    /// iPad: the chat list as a sidebar and the router's path as the detail; narrow windows collapse to one column.
    private var splitShell: some View {
        NavigationSplitView(preferredCompactColumn: $compactColumn) {
            roomListRoot
        } detail: {
            // The inspector hangs on the stack, not on a pushed room screen: presented from inside a destination it tore the
            // stack's content down ("Select a chat") while the router's path still held the room.
            NavigationStack(path: $router.path) {
                ContentUnavailableView("Select a chat", systemImage: "bubble.left.and.bubble.right")
                    .navigationDestination(for: ChatsRoute.self) { route in
                        destination(for: route)
                    }
            }
        }
        .inspector(isPresented: Binding(
            get: { inspectorModel != nil },
            set: { if !$0 { inspectorRoom = nil } }
        )) {
            if let model = inspectorModel, let room = inspectorRoom {
                roomInfoInspector(model, room: room).inspectorColumnWidth(min: 300, ideal: 340, max: 420)
            }
        }
        .onChange(of: router.path, initial: true) { compactColumn = router.path.isEmpty ? .sidebar : .detail }
        .onChange(of: router.path) { _, new in
            // The inspector follows the room on screen and closes with it.
            if inspectorRoom != nil {
                if case .room(let room, _) = new.last { inspectorRoom = room } else { inspectorRoom = nil }
            }
        }
        .onChange(of: inspectorRoom) { _, room in inspectorModel = room.map { root.makeRoomDetails(room: $0) } }
    }

    private func roomInfoInspector(_ model: RoomDetailsViewModel, room: RoomID) -> some View {
        NavigationStack {
            RoomDetailsView(
                model: model,
                profileSheet: { member, dismissProfile in
                    root.makeUserProfile(member: member, onOpenRoom: { target in
                        dismissProfile()
                        openOrPreviewRoom(target)
                    }).map { AnyView(UserProfileView(model: $0)) }
                },
                onOpenSuccessor: { openOrPreviewRoom($0) },
                onSearchInRoom: { pendingRoomSearch = room },
                onOpenBadges: { router.push(.roomBadges(room)) },
                onLeft: { inspectorRoom = nil; router.removeRoom(room) }
            )
        }
    }

    private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// What "Your collections" offers. Points: debug builds only until founder legal sign-off on wallet copy (`docs/coin/LEGAL_COPY_DRAFT.md`).
    private static var collections: [RoomCollection] {
        #if DEBUG
        RoomCollection.allCases
        #else
        RoomCollection.allCases.filter { $0 != .points }
        #endif
    }

    private static func route(for collection: RoomCollection) -> ChatsRoute {
        switch collection {
        case .mediaGallery: .globalMediaGallery
        case .daylog: .lifeShare
        case .cards: .cards
        case .points: .coin
        }
    }

    /// The room on screen (the last room on the path), `nil` on the chat list or a top-level destination.
    private var openRoom: RoomID? {
        for route in router.path.reversed() { if case .room(let room, _) = route { return room } }
        return nil
    }

    /// The hardware-keyboard actions of this window: the app's command set calls them through a focused scene value, so
    /// they work wherever the focus is, and ⌘F / ⌘I address the open chat when there is one.
    private var shortcutActions: ShortcutActions {
        ShortcutActions(
            hasOpenRoom: openRoom != nil,
            newChat: { startNewChat() },
            openSettings: { router.push(.settings) },
            search: {
                if let room = openRoom { pendingRoomSearch = room } else { searchPresented = true }
            },
            toggleRoomInfo: {
                guard let room = openRoom else { return }
                switch RoomInfoPresentation.style(isPad: Self.isPad, regularWidth: horizontalSizeClass == .regular) {
                case .inspector: inspectorRoom = inspectorRoom == room ? nil : room
                case .page: router.openRoomInfo(room)
                }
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
        // While locked nothing behind the lock screen can be reached; deep links, notification taps, Siri and shares still
        // set their state and show once Halo is unlocked.
        .disabled(root.appLock.isLocked)
        .accessibilityHidden(root.appLock.isLocked)
        .task {
            PushDelegate.onNotificationTap = { room, event in
                router.openRoom(room, focus: event)
            }
            if let pending = shell.takePendingOpen() { router.openRoom(pending.room, focus: pending.event) }
            root.shareHandoff.onSent = { room in router.openRoom(room) }
            await root.begin()
        }
        .preferredColorScheme(colorScheme)
        .overlay {
            // Hides the chats in the app switcher's snapshot (with App Lock on, `lockWindow` does it instead, always). Only while leaving (active → inactive → background), not
            // while launching or coming back, and without an icon (founder: "i can see the lock icon during the animation").
            if root.preferences.privacyBlur && !root.appLock.isEnabled && privacyCover {
                Group {
                    if reduceTransparency {
                        HaloColor.bgPrimary
                    } else {
                        Rectangle().fill(.ultraThinMaterial)
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        // Focus filter, only while Settings → Follow Focus filters is on (default off).
        .onChange(of: root.focus.chats, initial: true) { applyFocusFilter() }
        .onChange(of: root.preferences.followFocusFilter) { applyFocusFilter() }
        .onChange(of: root.openChat.pending, initial: true) { openRequestedChat() }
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
        .onChange(of: scenePhase, initial: true) {
            if LaunchTrace.isEnabled { LaunchTrace.note("phase:\(scenePhase)") }
            switch scenePhase {
            case .active:
                root.appLock.sceneDidBecomeActive()
                Task { await root.appLock.unlockOnArrival() }
            case .background: root.appLock.sceneDidEnterBackground()
            default: break
            }
        }
        .onChange(of: root.appLock.isEnabled, initial: true) { if root.appLock.isEnabled { lockWindow.prepare() } }
        .onChange(of: appLockCover, initial: true) {
            lockWindow.show(appLockCover, reduceMotion: HaloMotion.systemReduceMotion) { Task { await root.appLock.unlock() } }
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
        .onOpenURL { url in Task { await root.matrixLinks.handle(url) } }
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
        // A tap on a `matrix.to` link in a message stays in Halo; a web link goes to the system.
        .environment(\.openURL, OpenURLAction { url in
            guard MatrixLink.parse(url) != nil else { return .systemAction }
            Task { await root.matrixLinks.handle(url) }
            return .handled
        })
        .task { root.matrixLinks.open = { room, event in router.openRoom(room, focus: event) } }
        .onChange(of: router) { _, new in root.savedNavigation = new }  // kept while another account is on screen
        // Room links open the full room lifecycle preview sheet (public, knock, invite-only, banned, left).
        .onChange(of: root.matrixLinks.prompt) { _, prompt in
            if case .join(let address, let event) = prompt {
                root.matrixLinks.cancel()
                roomPreview = root.makeRoomPreview(address: address, focusEvent: event)
            }
        }
        .alert(
            matrixLinkTitle,
            isPresented: Binding(get: {
                if case .startChat = root.matrixLinks.prompt { return true }
                return false
            }, set: { if !$0 { root.matrixLinks.cancel() } }),
            presenting: root.matrixLinks.prompt
        ) { prompt in
            Button(matrixLinkAction(prompt)) { Task { await root.matrixLinks.confirm() } }
                .accessibilityIdentifier("matrix-link-confirm")
            Button("Cancel", role: .cancel) { root.matrixLinks.cancel() }
        } message: { prompt in Text(matrixLinkMessage(prompt)) }
        .sheet(item: $roomPreview) { previewModel in
            RoomPreviewSheet(
                model: previewModel,
                onOpenRoom: { room, event in
                    roomPreview = nil
                    router.openRoom(room, focus: event)
                },
                onDismiss: { roomPreview = nil }
            )
        }
        .sheet(isPresented: $showingInactiveRooms) {
            NavigationStack {
                InactiveRoomsView(model: root.makeInactiveRooms()) { room in
                    showingInactiveRooms = false
                    openOrPreviewRoom(room)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { showingInactiveRooms = false }
                    }
                }
            }
        }
        .alert(
            "Couldn't open the link",
            isPresented: Binding(get: { root.matrixLinks.failure != nil }, set: { if !$0 { root.matrixLinks.dismissFailure() } })
        ) {
            Button("OK", role: .cancel) { root.matrixLinks.dismissFailure() }
        } message: { Text(root.matrixLinks.failure ?? "") }
        // Notifications priming: explain why Halo needs notifications before showing the system prompt.
        .task(id: root.auth.screen) {
            guard root.push != nil, case .signedIn = root.auth.screen else { return }
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                UIApplication.shared.registerForRemoteNotifications()
            case .notDetermined where !notificationPrimingShown:
                showingNotificationPriming = true
            default:
                let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
                if root.preferences.lastSeenWhatsNewVersion != currentVersion {
                    showingWhatsNew = true
                }
            }
        }
        // Share extension: what another app shared waits in the App Group inbox until the person picks a chat.
        .task(id: root.auth.screen) {
            if case .signedIn = root.auth.screen { await root.shareHandoff.refresh() }
        }
        .sheet(isPresented: Binding(
            get: { root.shareHandoff.current != nil },
            set: { if !$0 { root.shareHandoff.sheetClosed() } }
        )) {
            ShareTargetPickerView(model: root.shareHandoff, targets: shareTargets)
        }
        .sheet(isPresented: $showingAccounts) {
            AccountSwitcherView(actions: AccountSwitcherActions(
                rows: { shell.switcherRows() },
                select: { await shell.switchTo($0) },
                add: { shell.beginAddAccount() },
                remove: { await shell.remove($0) }))
        }
        .sheet(isPresented: Binding(
            get: { shell.adding.map { $0 !== shell.active } ?? false },
            set: { if !$0 { Task { await shell.cancelAddAccount() } } }
        )) {
            if let adding = shell.adding, adding !== shell.active {
                NavigationStack {
                    SignInView(model: adding.auth)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Cancel") { Task { await shell.cancelAddAccount() } }
                                    .accessibilityIdentifier("add-account-cancel")
                            }
                        }
                }
            }
        }
        .sheet(isPresented: $showingWhatsNew) {
            let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            WhatsNewView(version: currentVersion) {
                root.preferences.lastSeenWhatsNewVersion = currentVersion
                showingWhatsNew = false
            }
        }
        .sheet(isPresented: $showingNotificationPriming) {
            NotificationPrimingView(
                onTurnOn: {
                    notificationPrimingShown = true
                    if (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) == true {  // best-effort: a refusal reads as no; the screen asks the system for the status afterwards
                        UIApplication.shared.registerForRemoteNotifications()
                    }
                    showingNotificationPriming = false
                },
                onNotNow: {
                    notificationPrimingShown = true
                    showingNotificationPriming = false
                }
            )
            .presentationDetents([.medium, .large])
        }
        .onChange(of: scenePhase) { old, new in
            switch new {
            case .active: privacyCover = false
            case .background: privacyCover = true
            case .inactive: privacyCover = old == .active  // leaving: cover; launching or returning: none
            @unknown default: break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            // Synchronously clear the shared foreground flag before iOS suspends or terminates the app so the NSE
            // never sees a stale foreground state.
            root.attentionCache.setForeground(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)) { _ in
            root.attentionCache.setForeground(false)
        }
        // Sync and periodic read-state auditing run only in the foreground.
        .task(id: scenePhase) {
            switch scenePhase {
            case .active:
                HaloDatabase.resumeAll()
                await root.setForeground(true)
                await root.readState.reconcile()
                if case .signedIn = root.auth.screen { await root.shareHandoff.refresh() }
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["halo.share.ready"])
                // Focus filter: the system's current filter is the truth; a change missed in the background is caught here.
                root.focus.chats = (try? await HaloFocusFilter.current)?.chats.domain  // best-effort: no Focus filter means all chats
                await root.receipts.flush()
                await root.renewForeground()
                await root.runLifeShareAutomation()
            case .background:
                BackgroundRefreshScheduler.schedule(log: root.log, interval: root.backgroundRefreshInterval)
                let lease = BackgroundTaskLease(name: "halo.receipts.flush", onEnd: { HaloDatabase.suspendAll() })
                defer { lease.end() }
                await root.setForeground(false)
                await root.receipts.flush()
                await root.readState.reconcile()
            case .inactive:
                let lease = BackgroundTaskLease(name: "halo.receipts.flush")
                defer { lease.end() }
                await root.setForeground(false)
                await root.receipts.flush()
            @unknown default:
                await root.setForeground(false)
            }
        }
    }

    private func startNewChat() {
        newChat = root.makeNewChat { room in
            newChat = nil
            router.openRoom(room)
        }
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
        Button("Accounts…", systemImage: "person.2") { shell.refreshRegistry(); showingAccounts = true }
    }

    /// Whether an account other than the one on screen has chats needing attention.
    private var otherAccountsNeedAttention: Bool {
        shell.registry.profiles.contains { profile in
            profile.id != shell.registry.activeID
                && root.attentionCache.attentionCount(account: AccountHash.of(profile.id)) > 0
        }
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
                // Media Gallery, Daylog, Cards and Points are behind the "Your collections" row above the chats.
                Button {
                    Task { await openSavedMessages() }
                } label: {
                    Label("Saved Messages", systemImage: "bookmark")
                }
                .accessibilityIdentifier("savedMessages")
                Button {
                    showingInactiveRooms = true
                } label: {
                    Label("Left & Pending Chats", systemImage: "tray")
                }
                .accessibilityIdentifier("more-inactive-rooms")
                if !root.botSenders.isEmpty {
                    Button {
                        router.push(.activity)
                    } label: {
                        Label("Activity", systemImage: "checklist")
                    }
                    .accessibilityIdentifier("more-activity")
                }
            }
        } label: {
            Image(systemName: root.roomList.filter == .all ? "ellipsis.circle" : "ellipsis.circle.fill")
        }
        .accessibilityLabel("More")
        .accessibilityIdentifier("more-menu")
    }

    /// Opens `room` directly when already joined, or opens `RoomPreviewSheet` (public, knock, invite-only, banned).
    private func openOrPreviewRoom(_ room: RoomID) {
        Task {
            let joined = await root.roomCoordinator.rooms.contains { $0.id == room && $0.membership == .joined }
            if joined {
                router.openRoom(room)
            } else {
                roomPreview = root.makeRoomPreview(address: room.rawValue)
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
                inspectorRoom: $inspectorRoom,
                openRoom: { openOrPreviewRoom($0) },
                openRoomInfo: { router.openRoomInfo(room) },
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
        case .roomInfo(let room):
            RoomDetailsScreen(
                root: root,
                room: room,
                openRoom: { openOrPreviewRoom($0) },
                onSearchInRoom: {
                    if case .roomInfo(room) = router.path.last { router.path.removeLast() }
                    pendingRoomSearch = room
                },
                onOpenBadges: { router.push(.roomBadges(room)) },
                onLeft: { router.removeRoom(room) }
            )
        case .roomBadges(let room):
            HaloBadgeScreen(root: root, room: room)
        case .thread(let room, let rootEvent, let focus):
            ThreadScreen(root: root, room: room, rootEvent: rootEvent, jumpTo: focus)
                .id(route)
        case .settings:
            SettingsView(config: root.makeSettingsConfiguration(onOpenStickers: {
                router.push(.stickerLibrary)
            }))
        case .stickerLibrary:
            StickerLibraryView(model: root.makeStickerLibrary())
        case .activity:
            BotActivityView(model: root.makeBotActivity()) { room, event in
                router.openRoom(room, focus: event)
            }
        case .collections:
            RoomCollectionsView(collections: Self.collections, waitingCards: root.waitingCards.count) { router.push(Self.route(for: $0)) }
        case .globalMediaGallery:
            GlobalMediaGalleryScreen(root: root) { room, event in
                router.openRoom(room, focus: event)
            }
        case .lifeShare:
            LifeShareScreen(root: root)
        case .cards:
            CardsScreen(root: root) { room, event in router.openRoom(room, focus: event) }
        case .coin:
            CoinScreen(root: root)
        case .coinLedger(let ledger, let seq):
            CoinScreen(root: root, focus: (ledger, seq))
        }
    }
}

/// Keeps a UIKit background-task assertion alive until `end()` or iOS's expiration handler.
@MainActor
private final class BackgroundTaskLease {
    private var id: UIBackgroundTaskIdentifier = .invalid
    private let onEnd: (@MainActor () -> Void)?

    init(name: String, onEnd: (@MainActor () -> Void)? = nil) {
        self.onEnd = onEnd
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        let ending = id
        id = .invalid
        onEnd?()
        UIApplication.shared.endBackgroundTask(ending)
    }
}

/// Keeps the view model alive for the lifetime of the pushed room screen.
private struct TimelineScreen: View {
    @State private var model: TimelineViewModel
    @State private var roomSearch: RoomSearchViewModel
    @State private var stickers: StickerPanelViewModel
    @State private var klipyGIFs: KlipyPanelModel?
    @State private var klipyStickers: KlipyPanelModel?
    /// The Share tab's LifeShare for this chat, one model for the room's life on screen.
    @State private var lifeSharePanel: LifeSharePanel?
    @State private var stickerToSave: PendingStickerSave?
    @State private var title = ""
    @Binding private var pendingRoomSearch: RoomID?
    @Binding private var inspectorRoom: RoomID?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private let root: AppRoot
    private let room: RoomID
    private let openRoom: @MainActor (RoomID) -> Void
    private let openRoomInfo: @MainActor () -> Void
    private let openThread: @MainActor (EventID) -> Void
    private let openThreadMessage: @MainActor (EventID, EventID) -> Void
    private let openCards: @MainActor () -> Void
    private let onRoomClosed: @MainActor () -> Void
    private let isCovered: Bool
    private let staysOpen: @MainActor (TimelineViewModel) -> Bool
    /// The Card Designer of this chat, opened from the attachment panel's More tab.
    private let cardDesigner: CardDesignerPanel?

    init(
        root: AppRoot,
        room: RoomID,
        jumpTo: EventID? = nil,
        pendingRoomSearch: Binding<RoomID?> = .constant(nil),
        inspectorRoom: Binding<RoomID?> = .constant(nil),
        openRoom: @escaping @MainActor (RoomID) -> Void,
        openRoomInfo: @escaping @MainActor () -> Void,
        openThread: @escaping @MainActor (EventID) -> Void,
        openThreadMessage: @escaping @MainActor (EventID, EventID) -> Void = { _, _ in },
        openCards: @escaping @MainActor () -> Void = {},
        openWallet: @escaping @MainActor (EventID, Int64) -> Void = { _, _ in },
        openBadges: @escaping @MainActor () -> Void = {},
        onRoomClosed: @escaping @MainActor () -> Void = {},
        isCovered: Bool,
        staysOpen: @escaping @MainActor (TimelineViewModel) -> Bool
    ) {
        self.isCovered = isCovered
        self.staysOpen = staysOpen
        self.openCards = openCards
        cardDesigner = root.makeCardDesignerPanel(room: room)
        self.openRoom = openRoom
        self.openRoomInfo = openRoomInfo
        self.openThread = openThread
        self.openThreadMessage = openThreadMessage
        self.onRoomClosed = onRoomClosed
        self.root = root
        self.room = room
        _pendingRoomSearch = pendingRoomSearch
        _inspectorRoom = inspectorRoom
        let timeline = root.makeRoomTimeline(room: room, jumpTo: jumpTo)
        root.configureCards(timeline, room: room)
        root.configureCoin(timeline, room: room, openWallet: openWallet)
        root.configureHaloBadges(timeline, room: room, openBadges: openBadges)
        _model = State(initialValue: timeline)
        _roomSearch = State(initialValue: root.makeRoomSearch(room: room, timeline: timeline))
        _lifeSharePanel = State(initialValue: root.makeLifeSharePanel(room: room))
        _stickers = State(initialValue: root.makeStickerPanel(room: room, timeline: timeline))
        _klipyGIFs = State(initialValue: root.makeKlipyPanel(.gifs, timeline: timeline))
        _klipyStickers = State(initialValue: root.makeKlipyPanel(.stickers, timeline: timeline))
    }

    /// The room's picture from the chat list (for a direct chat the other person's); `nil` shows the initial.
    private var roomAvatar: MediaRef? {
        guard case .loaded(_, let rows) = root.roomList.content else { return nil }
        return rows.first(where: { $0.id == room })?.avatar
    }

    /// On regular-width iPad, Room info docks as a trailing third column; on iPhone and
    /// compact Slide Over / Split View it pushes as a page on the navigation stack.
    private var usesInspector: Bool {
        RoomInfoPresentation.style(
            isPad: UIDevice.current.userInterfaceIdiom == .pad,
            regularWidth: horizontalSizeClass == .regular
        ) == .inspector
    }

    private func toggleRoomInfo() {
        if usesInspector {
            inspectorRoom = inspectorRoom == room ? nil : room
        } else {
            openRoomInfo()
        }
    }

    var body: some View {
        TimelineView(
            model: model,
            roomSearch: roomSearch,
            stickerPanel: { AnyView(StickerTabView(packs: stickers, klipy: klipyStickers)) },
            gifPanel: klipyGIFs.map { gifs -> @MainActor () -> AnyView in { AnyView(KlipyPanelView(model: gifs)) } },
            lifeShare: lifeSharePanel,
            cardDesigner: cardDesigner,
            onOpenCardCollection: openCards,
            onOpenThread: openThread,
            onOpenThreadMessage: openThreadMessage,
            onSaveAsSticker: { data, filename in
                stickerToSave = PendingStickerSave(data: data, filename: filename)
            },
            onOpenSuccessor: { successor in openRoom(successor) },
            onRoomClosed: { onRoomClosed() },
            onFirstRows: {
                root.roomOpen?.end()
                root.roomOpen = nil
            },
            onRowsDrawn: {
                root.roomFirstRows?.end()
                root.roomFirstRows = nil
            },
            isCovered: isCovered,
            staysOpen: { staysOpen(model) }
        )
        .onAppear { root.coveredTimelines.uncover(model) }
        .sheet(item: $stickerToSave) { pending in
            AddToStickerPackSheet(model: root.makeStickerLibrary(), imageData: pending.data, filename: pending.filename)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar {
            // Search and Room info share one glass capsule (founder, 2026-11-29): one pill, two buttons.
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 0) {
                    Button {
                        if roomSearch.isPresented { roomSearch.close() } else { roomSearch.open() }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.body.weight(.medium))
                            .foregroundStyle(roomSearch.isPresented ? HaloColor.accent : HaloColor.textPrimary)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Search in chat")
                    .accessibilityIdentifier("room-search-button")
                    Button { toggleRoomInfo() } label: {
                        AvatarView(name: title, ref: roomAvatar, size: 30, showsOuterFrame: false) { [roomList = root.roomList] in
                            await roomList.avatarData($0)
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Chat info")
                    .accessibilityIdentifier("roomInfo")
                }
                .padding(.horizontal, 2)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .onChange(of: pendingRoomSearch, initial: true) { _, target in
            guard target == room else { return }
            pendingRoomSearch = nil
            roomSearch.open()
        }
        .onChange(of: inspectorRoom) { _, new in
            // A rename made in the inspector shows in the title when it closes.
            if new == nil { Task { title = await root.roomName(room) ?? title } }
        }
        .task { title = await root.roomName(room) ?? String(localized: "Unnamed chat") }
        .onAppear { Task { title = await root.roomName(room) ?? title } }
    }
}

/// Pushed Room info page on the single `NavigationStack`.
private struct RoomDetailsScreen: View {
    @State private var model: RoomDetailsViewModel
    private let root: AppRoot
    private let openRoom: @MainActor (RoomID) -> Void
    private let onSearchInRoom: @MainActor () -> Void
    private let onOpenBadges: @MainActor () -> Void
    private let onLeft: @MainActor () -> Void

    init(
        root: AppRoot,
        room: RoomID,
        openRoom: @escaping @MainActor (RoomID) -> Void,
        onSearchInRoom: @escaping @MainActor () -> Void = {},
        onOpenBadges: @escaping @MainActor () -> Void = {},
        onLeft: @escaping @MainActor () -> Void
    ) {
        self.onOpenBadges = onOpenBadges
        self.root = root
        self.openRoom = openRoom
        self.onSearchInRoom = onSearchInRoom
        self.onLeft = onLeft
        _model = State(initialValue: root.makeRoomDetails(room: room))
    }

    var body: some View {
        RoomDetailsView(
            model: model,
            profileSheet: { member, dismissProfile in
                root.makeUserProfile(member: member, onOpenRoom: { target in
                    dismissProfile()
                    openRoom(target)
                }).map { AnyView(UserProfileView(model: $0)) }
            },
            onOpenSuccessor: { successor in openRoom(successor) },
            onSearchInRoom: onSearchInRoom,
            onOpenBadges: onOpenBadges,
            onLeft: onLeft
        )
    }
}

/// An account's last known name and photo, so the avatar button and the account switcher draw on the first frame.
/// One file per account in its own folder (`halo/<hash>/`), which removing the account deletes.
struct OwnProfileCache: Codable {
    var user: String?
    var name: String?
    var avatar: Data?

    private static func url(user: String) -> URL? {
        guard let account = try? UserID(user) else { return nil }
        return HaloShared.storeDirectory().appendingPathComponent("halo", isDirectory: true)
            .appendingPathComponent(AccountHash.of(account), isDirectory: true).appendingPathComponent("own-profile.json")
    }

    static func load(user: String?) -> OwnProfileCache? {
        guard let user, let url = url(user: user), let data = try? Data(contentsOf: url),
              let cached = try? JSONDecoder().decode(OwnProfileCache.self, from: data), cached.user == user else { return nil }
        return cached
    }

    static func save(_ cache: OwnProfileCache) {
        guard let user = cache.user, let url = url(user: user), let data = try? JSONEncoder().encode(cache) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// Focused thread timeline pushed on the single `NavigationStack`.
private struct ThreadScreen: View {
    @State private var model: TimelineViewModel

    init(root: AppRoot, room: RoomID, rootEvent: EventID, jumpTo: EventID? = nil) {
        let timeline = root.makeTimeline(room: room, threadRoot: rootEvent)
        timeline.initialEvent = jumpTo
        _model = State(initialValue: timeline)
    }

    var body: some View {
        TimelineView(model: model)
            .navigationTitle("Thread")
            .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    }
}

/// Receives the APNs device token and handles notification taps.
final class PushDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Hands the APNs token to every account's pusher.
    @MainActor static var onDeviceToken: (@MainActor (Data) async -> Void)?
    /// Opens a room in the account on screen (set by the root view).
    @MainActor static var onNotificationTap: (@MainActor (RoomID, EventID?) -> Void)?
    /// Opens a tapped notification's room in its account (`halo_account`), switching to it first when needed.
    @MainActor static var onNotificationOpen: (@MainActor (RoomID, EventID?, String?) async -> Void)?
    @MainActor static var onBackgroundPush: (@MainActor (String?) async -> UIBackgroundFetchResult)?
    @MainActor static var onNotificationAction: (@MainActor (NotificationAction, String?) async -> Void)?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationActions.register()  // Reply and Mark as read
        return true
    }

    /// Portrait on an iPhone, except while a picture or video fills the screen.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        MediaOrientation.supported(for: UIDevice.current.userInterfaceIdiom)
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in await Self.onDeviceToken?(deviceToken) }
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        let tag = userInfo[PushPayloadKey.account] as? String
        Task { @MainActor in
            let result = await Self.onBackgroundPush?(tag) ?? .noData
            completionHandler(result)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let threadID = response.notification.request.content.threadIdentifier
        let roomRaw = (userInfo["room_id"] as? String) ?? (threadID.isEmpty ? nil : threadID)
        let eventRaw = userInfo["event_id"] as? String
        guard let roomRaw, let room = try? RoomID(roomRaw) else { return completionHandler() }
        let event = eventRaw.flatMap { try? EventID($0) }
        let tag = userInfo[PushPayloadKey.account] as? String
        switch response.actionIdentifier {
        case NotificationActions.reply, NotificationActions.markRead:
            // iOS runs Halo in the background for these; the handler must finish before `completionHandler`, or the work is cut off.
            let action = NotificationAction(
                kind: response.actionIdentifier == NotificationActions.reply ? .reply : .markRead,
                room: room, text: (response as? UNTextInputNotificationResponse)?.userText,
                notification: response.notification.request.identifier, date: response.notification.date)
            // `completionHandler` isn't Sendable in UserNotifications; invoked once after handling on MainActor.
            nonisolated(unsafe) let completionHandler = completionHandler
            Task { @MainActor in
                await Self.onNotificationAction?(action, tag)
                completionHandler()
            }
        default:
            Task { @MainActor in
                await Self.onNotificationOpen?(room, event, tag)
            }
            completionHandler()
        }
    }
}

private struct PendingStickerSave: Identifiable {
    let id = UUID()
    let data: Data
    let filename: String
}

/// Keeps the global media gallery view model alive for the lifetime of the pushed preset room screen.
private struct GlobalMediaGalleryScreen: View {
    @State private var model: GlobalMediaGalleryViewModel
    @State private var stickerToSave: PendingStickerSave?
    private let root: AppRoot
    private let onJumpToMessage: @MainActor (RoomID, EventID) -> Void

    init(root: AppRoot, onJumpToMessage: @escaping @MainActor (RoomID, EventID) -> Void) {
        self.root = root
        _model = State(initialValue: root.makeGlobalMediaGallery())
        self.onJumpToMessage = onJumpToMessage
    }

    var body: some View {
        GlobalMediaGalleryView(
            model: model,
            onJumpToMessage: onJumpToMessage,
            onSaveAsSticker: { data, filename in
                stickerToSave = PendingStickerSave(data: data, filename: filename)
            }
        )
        .sheet(item: $stickerToSave) { pending in
            AddToStickerPackSheet(model: root.makeStickerLibrary(), imageData: pending.data, filename: pending.filename)
        }
    }
}

/// The Gallery tab's photo library, read through HaloPlatform.
extension PhotoLibraryBrowser {
    static let system = PhotoLibraryBrowser(
        access: { map(SystemPhotoBrowsing.access()) },
        requestAccess: { map(await SystemPhotoBrowsing.requestAccess()) },
        recent: { limit, includeVideos in
            SystemPhotoBrowsing.recent(limit: limit, includeVideos: includeVideos)
                .map { PhotoLibraryItem(id: $0.id, isVideo: $0.isVideo, duration: $0.duration) }
        },
        thumbnail: { id, pixels in await SystemPhotoBrowsing.thumbnail(id: id, pixels: pixels) },
        load: { id in
            switch await SystemPhotoBrowsing.load(id: id) {
            case .photo(let data, let filename)?: .photo(data: data, filename: filename)
            case .video(let url, let filename, let mime)?: .video(fileURL: url, filename: filename, mimeType: mime)
            case nil: nil
            }
        },
        changes: { SystemPhotoBrowsing.changes() },
        manageLimitedSelection: { SystemPhotoBrowsing.manageLimitedSelection() }
    )

    private static func map(_ access: SystemPhotoBrowsing.Access) -> PhotoLibraryAccess {
        switch access {
        case .notDetermined: .notDetermined
        case .full: .full
        case .limited: .limited
        case .denied: .denied
        }
    }
}
