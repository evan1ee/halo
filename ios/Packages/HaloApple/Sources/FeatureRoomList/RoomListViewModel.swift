import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation

/// The room list for the signed-in user: rows, filters, unread indicators, and room actions.
///
/// It follows the session: the list is subscribed while a session is ready and stopped otherwise.
@MainActor @Observable
public final class RoomListViewModel {
    public struct Row: Equatable, Identifiable, Sendable {
        public let id: RoomID
        public let name: String
        /// What the unread indicator shows (`ReadStatePolicy`); `.none` for a read room.
        public let display: DisplayCount
        /// Unread without needing attention (quiet room): the title is shown bold, with no badge.
        public let hasUnread: Bool
        /// An invitation not yet answered: the row offers Accept and Decline instead of opening the room.
        public let isInvite: Bool
        public let isFavourite: Bool
        /// Tagged `m.lowpriority`: the row sits in the collapsible "Low priority" section.
        public let isLowPriority: Bool
        public let isMuted: Bool
        /// The time of the newest event; `nil` for a room without one.
        public let lastActivity: Date?
        /// The newest message as one line ("Ann: see you at 5"); `nil` when there is none to show.
        public let preview: String?
        /// The newest message when it is a voice message, so its words can take the label's place.
        public let voicePreview: LatestMessagePreview?
        /// The newest message while the server hasn't confirmed it; `nil` otherwise.
        public let unsentPreview: LatestMessagePreview?
        public let isDirect: Bool
        /// The room's picture, or the other person's in a direct chat without one (`RoomSummary.listAvatar`); `nil` shows the initials.
        public let avatar: MediaRef?
        public let inviter: String?

        public init(
            id: RoomID, name: String, display: DisplayCount = .none, hasUnread: Bool = false, isInvite: Bool = false,
            isFavourite: Bool = false, isMuted: Bool = false, lastActivity: Date? = nil, preview: String? = nil,
            avatar: MediaRef? = nil, inviter: String? = nil, isLowPriority: Bool = false,
            voicePreview: LatestMessagePreview? = nil, isDirect: Bool = false, unsentPreview: LatestMessagePreview? = nil
        ) {
            self.unsentPreview = unsentPreview
            self.voicePreview = voicePreview
            self.isDirect = isDirect
            self.isLowPriority = isLowPriority
            self.inviter = inviter
            self.avatar = avatar
            self.preview = preview
            self.isFavourite = isFavourite
            self.isMuted = isMuted
            self.lastActivity = lastActivity
            self.isInvite = isInvite
            self.id = id
            self.name = name
            self.display = display
            self.hasUnread = hasUnread
        }
    }

    public enum Content: Equatable {
        case idle
        case loading
        case loaded(count: Int, rows: [Row])
        case failed(String)
    }

    public struct SyncNotice: Equatable, Sendable {
        /// Short enough for the header capsule.
        public let title: String
        /// The full sentence.
        public let text: String
        /// The SF Symbol shown beside the text.
        public let icon: String
        /// `false` while Halo is just catching up.
        public let isWarning: Bool
    }

    /// What the chat list's header capsule says: one short status at a time.
    public struct HeaderStatus: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            case connection(isWarning: Bool)
            case focus
            /// The person's own filter; tapping the capsule clears it.
            case filter
            case invitations
        }

        public let kind: Kind
        public let icon: String
        public let title: String
        /// The full sentence for VoiceOver.
        public let spoken: String
        /// Pending invitations the title doesn't mention, shown as a count beside it.
        public let otherInvitations: Int
    }

    /// A failed change to a chat, with what "Try again" repeats.
    public struct ActionFailure: Identifiable {
        /// New for every failure, so the same message failing twice is announced twice.
        public let id: Int
        public let message: String
        fileprivate let retry: @MainActor () async -> Void
    }

    public private(set) var content: Content = .idle
    /// Whether the list has shown rows (or an error) at least once since the session became ready.
    public private(set) var hasFirstContent = false
    /// Whether the app should keep the launch background over the chat screen: the session was restored at launch, the
    /// rows are not there yet, and the cover has not outlasted `launchCoverLimit`. It only bounds the wait; it never adds one.
    public var holdsLaunchCover: Bool { restoredAtLaunch == true && !hasFirstContent && !launchCoverExpired }
    /// `true` after `.launching`/`.restoring`, `false` after sign-in states; `nil` before the session was seen.
    private var restoredAtLaunch: Bool?
    private var launchCoverExpired = false
    private var launchCoverTask: Task<Void, Never>?
    /// Whether a sync response has been applied (`RoomReadSnapshot.present`); until then an empty list may just be "not synced yet".
    private var syncArrived = false
    private let launchCoverLimit: Duration
    private let avatarPrefetchLimit: Duration
    /// Orders concurrent `listChanged` runs: only the newest one publishes.
    private var listRun = 0
    /// Joined room IDs currently known to the room list (used by state restoration to prune left rooms).
    public var joinedRoomIDs: Set<RoomID> {
        guard case .loaded(_, let rows) = content else { return [] }
        return Set((rows + lowPriorityRows).filter { !$0.isInvite }.map(\.id))
    }

    /// The matching chats tagged low priority, in list order: shown in their own section below the others, collapsed unless
    /// `isLowPriorityExpanded`. Not paged: the section is collapsed by default and a person tags few chats.
    public private(set) var lowPriorityRows: [Row] = []
    /// Whether the "Low priority" section shows its chats. Starts collapsed on every launch.
    public var isLowPriorityExpanded = false
    /// Whether any chat shows something unread (a count, a dot, a bold title) before the filter, so "Mark all read" is offered only
    /// when it has something to do.
    public private(set) var hasUnreadChats = false
    /// "Mark all read" is running: the menu item waits instead of starting a second run.
    public private(set) var isMarkingAllRead = false
    /// Pending room invitations across all loaded rooms (before filter/paging), surfaced in the header capsule.
    public private(set) var inviteRows: [Row] = []
    /// Non-nil once trouble outlasted the grace period (`ConnectionStateMachine`); `nil` while launching, connecting or healthy.
    public private(set) var syncNotice: SyncNotice?

    /// The header capsule's status. Trouble with the connection comes first (nothing else can be acted on meanwhile), then
    /// what narrows the list (a Focus, else the person's own filter), then invitations. `nil` hides the capsule.
    public var headerStatus: HeaderStatus? { headerStatus(filterShownInList: false) }

    /// `filterShownInList`: the sidebar's filter chips already mark the person's own filter, so the capsule doesn't repeat it
    /// and is free for waiting invitations.
    func headerStatus(filterShownInList: Bool) -> HeaderStatus? {
        let invites = inviteRows.count
        if let syncNotice {
            return HeaderStatus(
                kind: .connection(isWarning: syncNotice.isWarning), icon: syncNotice.icon,
                title: syncNotice.title, spoken: syncNotice.text, otherInvitations: invites)
        }
        if isFocusFiltering, let chats = focusChats {
            let title = String(localized: "Showing \(chats.title.lowercased()) only", bundle: .module)
            return HeaderStatus(kind: .focus, icon: "moon.fill", title: title, spoken: title, otherInvitations: invites)
        }
        if filter != .all, !filterShownInList {
            return HeaderStatus(
                kind: .filter, icon: "line.3.horizontal.decrease", title: filter.title,
                spoken: String(localized: "Showing only \(filter.title)", bundle: .module), otherInvitations: filter == .invites ? 0 : invites)
        }
        guard invites > 0, filter != .invites else { return nil }
        let title = String(localized: "\(invites) invitations", bundle: .module)
        return HeaderStatus(kind: .invitations, icon: "envelope.open.fill", title: title, spoken: title, otherInvitations: 0)
    }

    /// Whether the capsule opens something: a connection status alone has nothing to act on.
    public var headerHasDetails: Bool { isFocusFiltering || !inviteRows.isEmpty }

    /// Invitations being accepted or declined: their buttons wait for the server's answer.
    public private(set) var answeringInvites: Set<RoomID> = []

    /// The list filter. Applied here to the rooms the coordinator holds; with classic sync every room is present.
    public var filter: RoomListFilter = .all {
        didSet {
            if filter != oldValue {
                visibleLimit = pageSize
                Task { await listChanged(lastStatus) }
            }
        }
    }

    // MARK: Spaces

    public private(set) var joinedSpaces: [SpaceSummary] = []
    public private(set) var invitedSpaces: [SpaceSummary] = []
    public private(set) var selectedSpaceID: RoomID?
    public private(set) var spaceUnread: [RoomID: SpaceUnreadIndicator] = [:]
    public private(set) var answeringSpaceInvites: Set<RoomID> = []
    private var hasLoadedSpacesOnce = false
    private var isRefreshingSpaces = false

    public var selectedSpace: SpaceSummary? {
        guard let selectedSpaceID else { return nil }
        return joinedSpaces.first { $0.id == selectedSpaceID }
    }

    public var topLevelJoinedSpaces: [SpaceSummary] {
        let topLevel = joinedSpaces.filter(\.isTopLevel)
        return (topLevel.isEmpty ? joinedSpaces : topLevel).sorted {
            let order = $0.name.localizedCaseInsensitiveCompare($1.name)
            return order == .orderedSame ? $0.id.rawValue < $1.id.rawValue : order == .orderedAscending
        }
    }

    public func selectSpace(_ id: RoomID?) {
        guard selectedSpaceID != id else { return }
        selectedSpaceID = id
        visibleLimit = pageSize
        Task { await listChanged(lastStatus) }
    }

    public func refreshSpaces() async {
        guard let spaces, !isRefreshingSpaces else { return }
        isRefreshingSpaces = true
        defer { isRefreshingSpaces = false }
        guard let loaded = try? await spaces.spaces() else { return }  // best-effort: chat list remains usable if space graph fails
        joinedSpaces = loaded.filter { $0.membership == .joined }
        invitedSpaces = loaded.filter { $0.membership == .invited }
        if let selectedSpaceID, !joinedSpaces.contains(where: { $0.id == selectedSpaceID }) {
            self.selectedSpaceID = nil
        }
        hasLoadedSpacesOnce = true
        if case .loaded = lastStatus { await listChanged(lastStatus) }
    }

    public func acceptSpaceInvite(_ id: RoomID) async {
        guard let spaces else { return }
        answeringSpaceInvites.insert(id)
        defer { answeringSpaceInvites.remove(id) }
        do throws(HaloError) {
            try await spaces.acceptInvite(to: id)
            actionFailure = nil
            await refreshSpaces()
        } catch {
            fail(HaloErrorCopy.message(for: error, during: .acceptInvitation)) { [weak self] in
                await self?.acceptSpaceInvite(id)
            }
        }
    }

    public func declineSpaceInvite(_ id: RoomID) async {
        guard let spaces else { return }
        answeringSpaceInvites.insert(id)
        defer { answeringSpaceInvites.remove(id) }
        do throws(HaloError) {
            try await spaces.declineInvite(to: id)
            actionFailure = nil
            await refreshSpaces()
        } catch {
            fail(HaloErrorCopy.message(for: error, during: .declineInvitation)) { [weak self] in
                await self?.declineSpaceInvite(id)
            }
        }
    }

    /// What the active Focus allows; `nil` when no Focus filter is on. It overrides `filter` until the person
    /// taps "Show all chats" or the Focus ends; their own `filter` choice is untouched.
    public private(set) var focusChats: FocusChats?
    private var focusSuspended = false

    /// The filter the list applies: the Focus's while it is on and not set aside, else the person's.
    public var effectiveFilter: RoomListFilter {
        if let focusChats, !focusSuspended { return focusChats.listFilter }
        return filter
    }

    /// Whether the list is currently narrowed by a Focus (for the banner).
    public var isFocusFiltering: Bool { focusChats != nil && !focusSuspended }

    /// Called when the Focus filter turns on, changes or off (`nil`).
    public func setFocus(_ chats: FocusChats?) {
        guard chats != focusChats else { return }
        focusChats = chats
        focusSuspended = false
        visibleLimit = pageSize
        Task { await listChanged(lastStatus) }
    }

    /// "Show all chats": sets the Focus filter aside until the Focus changes.
    public func suspendFocusFilter() {
        guard isFocusFiltering else { return }
        focusSuspended = true
        visibleLimit = pageSize
        Task { await listChanged(lastStatus) }
    }

    /// "Show all chats": clears whatever narrows the list now, the Focus or the person's own filter.
    public func showAllChats() {
        if isFocusFiltering { suspendFocusFilter() } else { filter = .all }
    }

    /// How many matching rows are rendered at once before the user scrolls to the bottom of the list.
    public let pageSize: Int
    public private(set) var visibleLimit: Int
    /// Whether more matching rooms exist below the currently rendered slice (`rows.count < totalMatching`).
    public private(set) var canShowMore = false

    /// Expands the rendered slice by one `pageSize` when the bottom of the room list is reached.
    public func showMore() async {
        guard canShowMore else { return }
        visibleLimit += pageSize
        await listChanged(lastStatus)
    }

    private let session: SessionCoordinator
    private let rooms: RoomListCoordinator
    private let readState: ReadStateCoordinator
    private let sync: SyncCoordinator?
    private let receipts: ReadReceiptCoordinator?
    private let actions: (any RoomPort)?
    private let spaces: (any SpacePort)?
    /// Told which rooms are at the top of the list, so their timelines can be prepared before they are opened.
    public var warm: (@Sendable ([RoomID]) async -> Void)?
    private var warmedTop: [RoomID] = []
    private let media: MediaLoader?
    private let drafts: DraftCoordinator?
    private var draftSnapshot = DraftCoordinator.Snapshot(account: nil, drafts: [:])
    /// The account whose session is ready; its drafts are the only ones shown.
    private var account: UserID?
    /// Offline or without an answer from the server for longer than the grace period.
    private var isOffline = false

    /// The avatar's image bytes (a small thumbnail); `nil` when there is no loader or the download failed, so the row keeps its initials.
    public func avatarData(_ ref: MediaRef) async -> Data? {
        guard let media else { return nil }
        return try? await media.thumbnail(ref, width: Self.avatarPixels, height: Self.avatarPixels)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }

    /// An avatar already fetched (by the first-paint prefetch or an earlier row), so a row can show its picture in its first
    /// frame. Read from the session's `MediaLoader`, the one byte cache, at the size the row loads with.
    public func cachedAvatar(_ ref: MediaRef) -> Data? { media?.cachedThumbnail(ref, width: Self.avatarPixels, height: Self.avatarPixels) }

    /// The size avatars are loaded at; `cachedAvatar` reads the same key.
    private static let avatarPixels = 96
    private static let prefetchedAvatarCount = 10
    /// The chat-list row's avatar size in points (`RoomListView`).
    public static let rowAvatarSize: CGFloat = 52
    private var tasks: [Task<Void, Never>] = []
    private var hasStarted = false
    private var roomStates: [RoomID: RoomReadState] = [:]
    private var lastStatus: RoomListCoordinator.Status = .idle
    /// Every row matching `effectiveFilter` (before `visibleLimit`), so chat-name search finds rooms beyond the first page.
    private var allMatchingRows: [Row] = []
    /// Every joined room regardless of active filter, low-priority tag, or paging (used by Share target picker and Quick Switcher).
    public private(set) var allJoinedRows: [Row] = []
    /// O(1) room-name and room-avatar lookup across every known room (regardless of `visibleLimit` or `effectiveFilter`) without registering view observation.
    @ObservationIgnored private var roomNamesByID: [RoomID: String] = [:]
    @ObservationIgnored private var roomAvatarsByID: [RoomID: MediaRef] = [:]

    /// The display name of `room` across all loaded rooms, or `nil` when unknown.
    public func roomName(for room: RoomID) -> String? { roomNamesByID[room] }

    /// The avatar reference of `room` across all loaded rooms, or `nil` when unknown or unset.
    public func roomAvatar(for room: RoomID) -> MediaRef? { roomAvatarsByID[room] }

    /// Rooms matching `trimmedQuery` across the full filtered room list (not just the first `visibleLimit` slice), capped at `limit` for smooth typing.
    public func matchingRows(for trimmedQuery: String, limit: Int = 50) -> [Row] {
        guard !trimmedQuery.isEmpty else {
            if case .loaded(_, let rows) = content { return rows }
            return []
        }
        var result: [Row] = []
        result.reserveCapacity(min(limit, allMatchingRows.count))
        for row in allMatchingRows where row.name.localizedCaseInsensitiveContains(trimmedQuery) {
            result.append(row)
            if result.count >= limit { break }
        }
        return result
    }

    /// Set when a swipe, menu or invitation action fails; cleared by the next successful action, a retry or when dismissed.
    public private(set) var actionFailure: ActionFailure?
    private var failureCount = 0

    public var actionError: String? { actionFailure?.message }

    public func dismissActionError() { actionFailure = nil }

    /// "Try again": repeats exactly the change that failed.
    public func retryFailedAction() async {
        guard let failure = actionFailure else { return }
        actionFailure = nil
        await failure.retry()
    }

    private func fail(_ message: String, retry: @escaping @MainActor () async -> Void) {
        failureCount += 1
        actionFailure = ActionFailure(id: failureCount, message: message, retry: retry)
    }

    /// The chat's name in a failure message.
    private func spokenName(_ room: RoomID) -> String {
        roomNamesByID[room] ?? String(localized: "this chat", bundle: .module)
    }

    private let guardTaps = ActionGuard()

    /// Restarts the room-list subscription after a failure.
    public func retry() async { await rooms.start() }

    /// Re-renders loaded rows (for example after returning from Settings).
    public func refresh() async {
        if case .loaded = lastStatus { await listChanged(lastStatus) }
        if spaces != nil { await refreshSpaces() }
    }

    public init(
        session: SessionCoordinator, rooms: RoomListCoordinator, readState: ReadStateCoordinator,
        sync: SyncCoordinator? = nil, receipts: ReadReceiptCoordinator? = nil,
        actions: (any RoomPort)? = nil, spaces: (any SpacePort)? = nil, media: MediaLoader? = nil, drafts: DraftCoordinator? = nil,
        pageSize: Int = 50, launchCoverLimit: Duration = .milliseconds(800), avatarPrefetchLimit: Duration = .milliseconds(150)
    ) {
        self.launchCoverLimit = launchCoverLimit
        self.avatarPrefetchLimit = avatarPrefetchLimit
        self.pageSize = max(1, pageSize)
        self.visibleLimit = max(1, pageSize)
        self.media = media
        self.drafts = drafts
        self.actions = actions
        self.spaces = spaces
        self.session = session
        self.rooms = rooms
        self.readState = readState
        self.sync = sync
        self.receipts = receipts
    }

    /// What a voice message in a room said, when this device knows.
    @ObservationIgnored public var spokenWords: (@MainActor (VoiceAudioKey, RoomID) -> String?)?

    /// A row's second line. A voice message shows its words, marked as spoken: they are not what the sender typed.
    public func previewLine(_ row: Row) -> String? {
        guard let preview = row.voicePreview, let audio = preview.voice, let words = spokenWords?(audio, row.id), !words.isEmpty else { return row.preview }
        return preview.saying("🎤 " + words).line(isDirect: row.isDirect)
    }

    /// What a row says in place of its newest message while something of the user's own isn't sent, with the text it is about;
    /// `nil` for the normal preview. Read while drawing, so typing or losing the connection redraws rows without building the
    /// list again: neither changes its order, filters or counts.
    public func status(_ row: Row) -> (status: ChatRowStatus, text: String)? {
        guard !row.isInvite else { return nil }
        let draft = draftSnapshot.account == account && account != nil ? draftSnapshot.drafts[row.id] : nil
        let status = ChatRowStatus.of(
            sendState: row.unsentPreview?.sendState ?? .sent, draft: draft,
            hasUnread: row.hasUnread || row.display != .none, isOffline: isOffline)
        switch status {
        case nil: return nil
        case .draft(let text): return (.draft(text), text)
        case .some(let status): return (status, row.unsentPreview?.text ?? "")
        }
    }

    public func markRead(_ room: RoomID) async {
        guard let receipts else { return }
        let latest = await rooms.rooms.first { $0.id == room }?.latestEvent?.timestamp
        await perform("read:\(room.rawValue)", failure: String(localized: "Couldn't mark \(spokenName(room)) as read.", bundle: .module)) { () async throws(HaloError) in try await receipts.markRoomRead(room, latestEventTime: latest) }
    }

    /// "Mark all read" (chat-list menu): every chat that shows anything unread, low-priority ones included, through
    /// `ReadStateCoordinator.markAllRead()`, which reads them a few at a time. The list keeps scrolling meanwhile; chats that
    /// can't be marked are said once, the others are read anyway.
    public func markAllRead() async {
        guard !isMarkingAllRead else { return }
        isMarkingAllRead = true
        defer { isMarkingAllRead = false }
        let result = await readState.markAllRead()
        if result.failed > 0 {
            fail(String(localized: "Some chats couldn't be marked as read.", bundle: .module)) { [weak self] in await self?.markAllRead() }
        } else {
            actionFailure = nil
        }
    }

    /// Swipe or menu: add or remove a chat from the low-priority section (`m.lowpriority`).
    public func toggleLowPriority(_ row: Row) async {
        guard let actions else { return }
        let failure = row.isLowPriority
            ? String(localized: "Couldn't remove \(row.name) from low priority.", bundle: .module)
            : String(localized: "Couldn't move \(row.name) to low priority.", bundle: .module)
        await perform("lowpriority:\(row.id.rawValue)", failure: failure) { () async throws(HaloError) in try await actions.setLowPriority(!row.isLowPriority, in: row.id) }
    }

    public func markUnread(_ room: RoomID) async {
        guard let receipts else { return }
        await perform("unread:\(room.rawValue)", failure: String(localized: "Couldn't mark \(spokenName(room)) as unread.", bundle: .module)) { () async throws(HaloError) in try await receipts.markRoomUnread(room) }
    }

    /// Accepts an invitation; the room then arrives as joined with the next sync.
    public func acceptInvite(_ room: RoomID) async {
        guard let actions else { return }
        await answer(room, failure: String(localized: "Couldn't join \(spokenName(room)).", bundle: .module)) { () async throws(HaloError) in try await actions.acceptInvite(room) }
    }

    /// What the user has asked to see of invitations, by room.
    public private(set) var invitePreviews: [RoomID: RoomInvitePreview] = [:]

    /// Loads the room's topic and size for an invitation row; a failure says it was the details that couldn't be loaded.
    public func previewInvite(_ room: RoomID) async {
        guard let actions else { return }
        do {
            invitePreviews[room] = try await actions.invitePreview(room)
            actionFailure = nil
        } catch {
            fail(String(localized: "The invitation's details couldn't be loaded.", bundle: .module)) { [weak self] in await self?.previewInvite(room) }
        }
    }

    public func declineInvite(_ room: RoomID) async {
        guard let actions else { return }
        await answer(room, failure: String(localized: "Couldn't decline the invitation to \(spokenName(room)).", bundle: .module)) { () async throws(HaloError) in try await actions.declineInvite(room) }
    }

    public func toggleFavourite(_ row: Row) async {
        guard let actions else { return }
        let failure = row.isFavourite
            ? String(localized: "Couldn't remove \(row.name) from favourites.", bundle: .module)
            : String(localized: "Couldn't add \(row.name) to favourites.", bundle: .module)
        await perform("favourite:\(row.id.rawValue)", failure: failure) { () async throws(HaloError) in try await actions.setFavourite(!row.isFavourite, in: row.id) }
    }

    /// Swipe: mute, or back to all messages when already muted.
    public func toggleMute(_ row: Row) async {
        guard let actions else { return }
        let failure = row.isMuted
            ? String(localized: "Couldn't unmute \(row.name).", bundle: .module)
            : String(localized: "Couldn't mute \(row.name).", bundle: .module)
        await perform("mute:\(row.id.rawValue)", failure: failure) { () async throws(HaloError) in try await actions.setNotificationMode(row.isMuted ? .allMessages : .mute, in: row.id) }
    }

    /// Accepts or declines an invitation. One key for both, so Decline can't overtake an Accept still on its way.
    private func answer(_ room: RoomID, failure: String, _ action: @escaping @MainActor () async throws(HaloError) -> Void) async {
        await perform("invite:\(room.rawValue)", failure: failure) { [weak self] () async throws(HaloError) in
            self?.answeringInvites.insert(room)
            defer { self?.answeringInvites.remove(room) }
            try await action()
        }
    }

    /// Runs one change to a room; a second tap on the same one while it runs does nothing, and a failure says what failed.
    private func perform(_ key: String, failure: String, _ action: @escaping @MainActor () async throws(HaloError) -> Void) async {
        await guardTaps.run(key) {
            do {
                try await action()
                actionFailure = nil
            } catch {
                fail(failure) { [weak self] in await self?.perform(key, failure: failure, action) }
            }
        }
    }

    isolated deinit {
        tasks.forEach { $0.cancel() }
        launchCoverTask?.cancel()
    }

    /// Starts following the session, the list, and the single read-state stream. Call once when the screen appears.
    public func start() async {
        guard !hasStarted else { return }  // the app root and the view both call it
        hasStarted = true
        let sessionStates = await session.states()
        let listStatuses = await rooms.statuses()
        let readStates = await readState.states()
        let summaries = await rooms.summaryChanges()
        let snapshots = await rooms.readSnapshots()
        var follow: [Task<Void, Never>] = []
        if let sync {
            let connections = await sync.connectionStates()
            follow.append(Task { [weak self] in
                for await state in connections { self?.connectionChanged(state) }
            })
        }
        follow.append(Task { [weak self] in
            for await states in readStates { await self?.readStatesChanged(states) }
        })
        // Renames, favourites and new latest events don't change the read states.
        follow.append(Task { [weak self] in
            for await _ in summaries { await self?.summariesChanged() }
        })
        follow.append(Task { [weak self] in
            for await snapshot in snapshots { await self?.snapshotChanged(snapshot) }
        })
        if let drafts {
            let changes = await drafts.changes()
            follow.append(Task { [weak self] in
                for await snapshot in changes { self?.draftsChanged(snapshot) }
            })
        }
        let coordinator = rooms
        tasks = follow + [
            Task { [weak self] in
                await Self.followSession(sessionStates, rooms: coordinator) { state in self?.sessionStateObserved(state) }
            },
            Task { [weak self] in
                for await status in listStatuses { await self?.listChanged(status) }
            },
        ]
    }

    /// Starts and stops the list with the session on the coordinator actor, so neither waits for the main actor (which is
    /// busy building the first screen at launch). Only the view model's bookkeeping hops to the main actor, in order.
    @concurrent
    private static func followSession(
        _ states: AsyncStream<SessionCoordinator.State>, rooms: RoomListCoordinator,
        observe: @MainActor @Sendable (SessionCoordinator.State) -> Void
    ) async {
        for await state in states {
            if case .ready = state { await rooms.start() } else { await rooms.stop() }
            await observe(state)
        }
    }

    /// Bookkeeping for the launch cover: how this launch got its session, and when the cover's time is up.
    func sessionStateObserved(_ state: SessionCoordinator.State) {
        if case .ready(let user) = state { account = user } else { account = nil }
        switch state {
        case .launching, .restoring:
            restoredAtLaunch = true
        case .signedOut, .discovering, .choosingMethod, .authenticating, .linking:
            restoredAtLaunch = false
        case .ready:
            guard restoredAtLaunch == true, !hasFirstContent, !launchCoverExpired, launchCoverTask == nil else { return }
            let limit = launchCoverLimit
            if limit <= .zero {
                launchCoverExpired = true
                return
            }
            launchCoverTask = Task { [weak self] in
                do { try await Task.sleep(for: limit) } catch { return }
                self?.launchCoverExpired = true
            }
        case .restoreFailed, .softLoggedOut, .signingOut:
            break
        }
    }

    /// The first sync response (`present != nil`) ends the "not synced yet" doubt about an empty list.
    func snapshotChanged(_ snapshot: RoomReadSnapshot) async {
        let arrived = snapshot.present != nil
        guard arrived != syncArrived else { return }
        syncArrived = arrived
        if arrived, content == .loading, case .loaded = lastStatus { await listChanged(lastStatus) }
    }

    func connectionChanged(_ state: ConnectionState) {
        syncNotice = Self.syncNotice(for: state)
        if case .offline = state { isOffline = true } else { isOffline = false }
    }

    func draftsChanged(_ snapshot: DraftCoordinator.Snapshot) { draftSnapshot = snapshot }

    static func syncNotice(for state: ConnectionState) -> SyncNotice? {
        switch state {
        case .initializing, .connecting, .connected: nil
        case .reconnecting:
            SyncNotice(title: String(localized: "Reconnecting…", bundle: .module), text: String(localized: "Reconnecting…", bundle: .module), icon: "arrow.triangle.2.circlepath", isWarning: false)
        case .offline(.noNetwork):
            SyncNotice(title: String(localized: "Offline", bundle: .module), text: String(localized: "Offline — waiting for network", bundle: .module), icon: "wifi.slash", isWarning: true)
        case .offline(.serverUnreachable):
            SyncNotice(title: String(localized: "Can't reach server", bundle: .module), text: String(localized: "Can't reach the server — retrying", bundle: .module), icon: "exclamationmark.icloud", isWarning: true)
        }
    }

    func summariesChanged() async {
        if case .loaded = lastStatus { await listChanged(lastStatus) }
    }

    func readStatesChanged(_ states: [RoomID: RoomReadState]) async {
        roomStates = states
        if case .loaded = lastStatus { await listChanged(lastStatus) }
    }

    /// Invitations, then favourites, then the rest; each part keeps the order it came in (newest first). Sorted here and not in the
    /// room list port, so search, sharing and the quick switcher stay by latest activity.
    static func favouritesFirst(_ rows: [Row]) -> [Row] {
        guard rows.contains(where: \.isFavourite) else { return rows }
        return rows.filter(\.isInvite) + rows.filter { !$0.isInvite && $0.isFavourite } + rows.filter { !$0.isInvite && !$0.isFavourite }
    }

    /// Whether a room belongs to the chosen filter; an invitation shows under All and Invites only.
    static func includes(_ filter: RoomListFilter, room: RoomSummary, row: Row) -> Bool {
        switch filter {
        case .all: true
        case .unread: !row.isInvite && (row.hasUnread || row.display != .none)
        case .people: room.membership == .joined && room.isDirect
        case .rooms: room.membership == .joined && !room.isDirect
        case .favourites: room.membership == .joined && room.isFavourite
        case .invites: row.isInvite
        }
    }

    func listChanged(_ status: RoomListCoordinator.Status) async {
        lastStatus = status
        listRun += 1
        let run = listRun
        switch status {
        case .idle:
            // The session is gone or changed (sign-out, account switch): nothing of the old account may stay on screen.
            allMatchingRows = []
            allJoinedRows = []
            lowPriorityRows = []
            inviteRows = []
            actionFailure = nil  // its retry would act on the next account
            hasUnreadChats = false
            isLowPriorityExpanded = false
            joinedSpaces = []
            invitedSpaces = []
            selectedSpaceID = nil
            spaceUnread = [:]
            answeringSpaceInvites = []
            hasLoadedSpacesOnce = false
            roomNamesByID = [:]
            roomAvatarsByID = [:]
            media?.clearCache()  // the avatars' bytes too: they are read without waiting
            hasFirstContent = false
            launchCoverTask?.cancel()
            launchCoverTask = nil
            content = .idle
        case .loading:
            // A resubscription (after a diff that didn't apply) keeps the rows it already shows; they refresh with its first diff.
            if case .loaded = content { return }
            content = .loading
        case .loaded(let count):
            let currentRooms = await rooms.rooms
            // A new sign-in has no rooms until its first sync response: "no rooms yet" would be a lie, so keep loading.
            if currentRooms.isEmpty, !syncArrived, restoredAtLaunch == false {
                content = .loading
                return
            }
            let currentStates = await readState.roomStates
            roomStates = currentStates
            var names: [RoomID: String] = Dictionary(minimumCapacity: currentRooms.count)
            var avatars: [RoomID: MediaRef] = [:]
            let rows = currentRooms.map { room in
                let displayName = room.name ?? String(localized: "Unnamed room", bundle: .module)
                names[room.id] = displayName
                if let avatar = room.listAvatar { avatars[room.id] = avatar }
                let state = currentStates[room.id]
                return Row(
                    id: room.id, name: displayName,
                    display: state?.display ?? .none, hasUnread: state?.hasUnread ?? false,
                    isInvite: room.membership == .invited,
                    isFavourite: room.isFavourite, isMuted: room.read.mode == .mute, lastActivity: room.latestEvent?.timestamp,
                    preview: room.preview?.line(isDirect: room.isDirect), avatar: room.listAvatar, inviter: room.inviter,
                    isLowPriority: room.isLowPriority && room.membership == .joined,
                    voicePreview: room.preview?.voice == nil ? nil : room.preview, isDirect: room.isDirect,
                    unsentPreview: room.preview?.sendState == .sent ? nil : room.preview)
            }
            let anyUnread = rows.contains { !$0.isInvite && ($0.hasUnread || $0.display != .none) }
            if anyUnread != hasUnreadChats { hasUnreadChats = anyUnread }
            let invites = rows.filter(\.isInvite)
            if invites != inviteRows { inviteRows = invites }
            let joined = rows.filter { !$0.isInvite }
            if joined != allJoinedRows { allJoinedRows = joined }
            roomNamesByID = names
            roomAvatarsByID = avatars
            let lowPriorityIDs = Set(currentRooms.filter { $0.isLowPriority && $0.membership == .joined }.map(\.id))
            let spacesMap = Dictionary(uniqueKeysWithValues: joinedSpaces.map { ($0.id, $0) })
            if !joinedSpaces.isEmpty {
                var unreadMap: [RoomID: SpaceUnreadIndicator] = [:]
                for space in joinedSpaces {
                    unreadMap[space.id] = SpacePolicy.unreadIndicator(
                        for: space.id, spacesByID: spacesMap, roomStates: currentStates, lowPriority: lowPriorityIDs
                    )
                }
                if unreadMap != spaceUnread { spaceUnread = unreadMap }
            } else if !spaceUnread.isEmpty {
                spaceUnread = [:]
            }
            let allowedBySpace = SpacePolicy.filteredRoomIDs(selectedSpace: selectedSpaceID, spacesByID: spacesMap)
            let matching = zip(currentRooms, rows).filter { room, row in
                if let allowedBySpace, !allowedBySpace.contains(room.id) { return false }
                return Self.includes(effectiveFilter, room: room, row: row)
            }.map(\.1)
            allMatchingRows = matching
            let lowPriority = matching.filter(\.isLowPriority)
            if lowPriority != lowPriorityRows { lowPriorityRows = lowPriority }
            let regular = Self.favouritesFirst(lowPriority.isEmpty ? matching : matching.filter { !$0.isLowPriority })
            let visible = Array(regular.prefix(visibleLimit))
            canShowMore = regular.count > visible.count
            if !hasFirstContent {
                await prefetchAvatars(for: visible)
                guard run == listRun else { return }  // a newer change arrived meanwhile and publishes instead
            }
            content = .loaded(count: effectiveFilter == .all ? count : matching.count, rows: visible)
            markFirstContent()
            if spaces != nil, !hasLoadedSpacesOnce {
                Task { [weak self] in await self?.refreshSpaces() }
            }
            let invited = Set(rows.filter(\.isInvite).map(\.id))
            invitePreviews = invitePreviews.filter { invited.contains($0.key) }  // accepted or declined: the preview goes with it
            // Only a change at the top of the list asks for new timelines; most sync updates leave it as it is.
            let top = Array(regular.filter { !$0.isInvite }.prefix(6).map(\.id))
            if let warm, top != warmedTop {
                warmedTop = top
                Task { await warm(top) }
            }
        case .failed:
            content = .failed(String(localized: "The room list couldn't be loaded.", bundle: .module))
            markFirstContent()
        }
    }

    private func markFirstContent() {
        hasFirstContent = true
        launchCoverTask?.cancel()
        launchCoverTask = nil
    }

    /// Fetches the avatars of the first rows so their pictures are in the first frame. Waits for them for at most
    /// `avatarPrefetchLimit`; whatever finishes later still lands in the cache.
    private func prefetchAvatars(for rows: [Row]) async {
        guard let media else { return }
        var refs: [MediaRef] = []
        for row in rows.prefix(Self.prefetchedAvatarCount) {
            if let ref = row.avatar, media.cachedThumbnail(ref, width: Self.avatarPixels, height: Self.avatarPixels) == nil, !refs.contains(ref) { refs.append(ref) }
        }
        guard !refs.isEmpty else { return }
        let gate = PrefetchGate(count: refs.count)
        for ref in refs {
            Task {
                let data = try? await media.thumbnail(ref, width: Self.avatarPixels, height: Self.avatarPixels)  // best-effort: a picture that can't load keeps its initials
                if let data {
                    // Decoded here too, off the main actor: bytes alone still left the row's first frame with initials
                    // until its own decode finished (seen on the iPhone 16 as a flash at the list's top left).
                    _ = await ImagePipeline.decode(data, maxPixel: AvatarCircle.imagePixelSize(size: Self.rowAvatarSize, showsOuterFrame: false))
                }
                gate.oneFinished()
            }
        }
        let limit = avatarPrefetchLimit
        let timer = Task {
            do { try await Task.sleep(for: limit) } catch { return }
            gate.open()
        }
        await gate.wait()
        timer.cancel()
    }
}

/// Lets `prefetchAvatars` wait until every fetch finished or the limit opened it, whichever comes first.
@MainActor
private final class PrefetchGate {
    private var remaining: Int
    private var isOpen = false
    private var waiter: CheckedContinuation<Void, Never>?

    init(count: Int) { remaining = count }

    func oneFinished() {
        remaining -= 1
        if remaining <= 0 { open() }
    }

    func open() {
        isOpen = true
        waiter?.resume()
        waiter = nil
    }

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiter = $0 }
    }
}

extension RoomListFilter {
    /// The filter's name, as the filter menu has it.
    var title: String {
        switch self {
        case .all: String(localized: "All", bundle: .module)
        case .unread: String(localized: "Unread", bundle: .module)
        case .people: String(localized: "People", bundle: .module)
        case .rooms: String(localized: "Rooms", bundle: .module)
        case .favourites: String(localized: "Favourites", bundle: .module)
        case .invites: String(localized: "Invites", bundle: .module)
        }
    }
}
