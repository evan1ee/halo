import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation

@MainActor @Observable
public final class TimelineViewModel {
    public enum Content: Equatable {
        case opening
        case live(rows: [TimelineRow], isPaginating: Bool, canLoadEarlier: Bool, paginationError: String?)
        case failed(String)

        var lastRowID: String? {
            if case .live(let rows, _, _, _) = self { rows.last?.id } else { nil }
        }
    }

    public internal(set) var content: Content = .opening
    /// The live rows as the list shows them: photos sent in a row are one item. Always set together with `content`.
    public internal(set) var entries: [TimelineEntry] = []
    /// Which photo of each stack is open.
    public let photoStacks = PhotoStackModel()

    /// Dice, effects and the other interactive messages of this room (ADR-0028).
    public let interactive: TimelineInteractiveModel
    /// Halo Cards in this room: steps sent from a card in the chat, and the history sheet (ADR-0030).
    public let cards = TimelineCardModel()
    /// Halo Coin transfer notices and what the account's ledger says about them.
    public let coin = TimelineCoinModel()
    public let badges = TimelineBadgeModel()
    public let composer = TimelineComposerModel()
    /// Whether this room can still be used, and whether it is encrypted.
    public let lifecycle: TimelineLifecycleModel
    public let mediaState: TimelineMediaModel
    /// Where the reader is in the list, and jumping to a message.
    public let navigation: TimelineNavigationModel
    /// Selecting several messages to copy, forward or delete together.
    public let selection = TimelineSelectionModel()
    public let reminders: TimelineReminderModel
    public let scheduling: TimelineScheduleModel
    public let transcripts: TimelineTranscriptModel
    public let translations: TimelineTranslationModel
    let liveLocationCoordinator: LiveLocationCoordinator
    public internal(set) var liveLocationState: LiveLocationCoordinator.State = .idle

    public var isSharingLiveLocation: Bool {
        switch liveLocationState {
        case .active, .stopping: true
        case .idle, .starting: false
        }
    }

    /// Whether typing notices are sent while the user composes (Settings → Privacy → Typing notices).
    public internal(set) var sendsTypingNotices: @MainActor () -> Bool = { true }
    /// KLIPY GIFs and stickers; `nil` hides them, and KLIPY links then show as plain links.
    public var klipy: KlipyCatalog?
    /// Link previews; `nil` shows none. Asked only while Settings → Privacy → Link previews is on.
    public internal(set) var linkPreviews: LinkPreviewCoordinator?
    var emojiStatuses: EmojiStatusDirectory?
    var stickers: StickerLibrary?
    var encryption: EncryptionCoordinator?
    /// What unreadable messages are explained with (`UnreadableMessagePolicy`).
    var encryptionStatus = EncryptionStatus.unknown
    var encryptionObservation: Task<Void, Never>?

    func loadMembersIfNeeded() {
        guard !composer.membersRequested else { return }
        composer.membersRequested = true
        Task {
            if let loaded = try? await coordinator.openSession().members() { composer.members = loaded } else { composer.membersRequested = false }  // best-effort: a read or a cache; a miss changes nothing the person sees
        }
    }

    func loadEmoticonsIfNeeded() {
        guard !composer.emoticonsRequested, let stickers else { return }
        composer.emoticonsRequested = true
        Task { [weak self, room] in
            await stickers.load(currentRoom: room)
            let loaded = await stickers.customEmoticons()
            self?.composer.availableEmoticons = loaded
        }
    }

    public func emoticonData(for mxcURL: String) async -> Data? {
        guard mxcURL.hasPrefix("mxc://"), let media else { return nil }
        return try? await media.thumbnail(MediaRef(token: mxcURL), width: 64, height: 64)  // best-effort: falls back to shortcode text when image cannot load
    }

    /// The device preferences that keep the emoji recents; `nil` keeps them in memory for this model only.
    public internal(set) var preferences: PreferencesStore? {
        get { composer.preferences }
        set {
            composer.preferences = newValue
            interactive.preferences = newValue
        }
    }

    /// "Alice is typing…", or `nil` when nobody else is.
    public internal(set) var typingText: String?
    /// Contacts whose identity changed and wasn't accepted yet, shown above the composer until handled.
    public internal(set) var identityNotices: [IdentityNotice] = []
    /// Names of the loaded timeline's senders, for the reasons a send was refused.
    var senderNames: [UserID: String] = [:]
    /// Double-tap protection for changes to messages.
    let actions = ActionGuard()
    public static let quickReactions = ["👍", "❤️", "😂"]
    /// The emoji offered by the picker (a fixed set; the quick row of the menu is `quickReactions`).
    public static let pickerEmoji = [
        "👍", "👎", "❤️", "😂", "😮", "😢", "😡", "🎉", "🙏", "👏", "🔥", "💯", "✅", "❌", "👀", "🤔",
        "😀", "😅", "😉", "😍", "😘", "😎", "🥳", "😴", "🤯", "😬", "🙄", "🤗", "😇", "🤝", "💪", "🙌",
        "👋", "✌️", "👌", "🤞", "🫡", "🫶", "💔", "💙", "💚", "⭐️", "✨", "🚀", "☕️", "🍕", "🎂", "🌈",
    ]

    let coordinator: TimelineCoordinator
    let media: MediaLoader?
    let previewsAllowed: (@Sendable () async -> Bool)?
    /// The row made for each item the last time, reused while the item and its narrow external dependencies
    /// (calendar day for dividers, profiles for its readers, names for its send failure)
    /// are unchanged: a new member speaking maps one row, not the whole room.
    struct RowCacheEntry {
        let item: TimelineItem
        let context: Int
        let row: TimelineRow
    }
    var rowCache: [TimelineItemID: RowCacheEntry] = [:]
    /// How many rows `row(_:)` made through `buildRows` (read by the row-cache regression test).
    var rowsMapped = 0
    var observation: Task<Void, Never>?
    let dateFormatter: DateFormatter
    let timeFormatter: DateFormatter
    let editTimeFormatter: DateFormatter
    let infoTimeFormatter: DateFormatter
    let receipts: ReadReceiptCoordinator?
    let drafts: DraftCoordinator?
    let imagePreparer: (any ImagePreparing)?
    let videoPreparer: (any VideoPreparing)?
    let room: RoomID?
    let dwell: Duration
    let sleep: @Sendable (Duration) async throws -> Void
    let now: @Sendable () -> Date
    var readTracker = TimelineReadTracker()
    /// The confirmed messages each list item on screen holds, by item.
    private var shownEvents: [String: Set<EventID>] = [:]
    var isActive = true
    /// `false` while the model was started ahead of its screen (`startAhead`, a warm model for the top of the chat list):
    /// it then reports nothing, no read receipt, no seen event, no own message as read, no `m.marked_unread` clearing.
    public internal(set) var isPresented = true
    /// Told once when a model started ahead of its screen is shown (`present`).
    public var onPresented: (@MainActor () -> Void)?
    /// The items of the last live snapshot, for what is worked out again when a model started ahead is shown.
    var lastItems: [TimelineItem] = []
    var clearedMarkedUnread = false
    /// The row currently being forwarded in `ForwardSheet`, if any.
    public private(set) var forwardingRow: TimelineRow?
    /// Executes multi-target message forwarding.
    public internal(set) var forwarder: ForwardCoordinator?
    /// Loads the room encryption state and joined destination chats for `ForwardSheet`.
    public internal(set) var loadForwardTargets: (@Sendable () async -> (sourceIsEncrypted: Bool, targets: [ForwardTarget]))?
    public var canForward: Bool { forwarder != nil && loadForwardTargets != nil }

    public func beginForward(_ row: TimelineRow) {
        guard row.canForward, canForward else { return }
        forwardingRow = row
    }

    public func cancelForward() {
        forwardingRow = nil
    }

    public func makeForwardViewModel(for row: TimelineRow) -> ForwardViewModel? {
        guard let payload = row.forwardPayload, let forwarder, let loadForwardTargets else { return nil }
        return ForwardViewModel(payload: payload, forwarder: forwarder, loadTargets: loadForwardTargets)
    }

    /// Builds the report sheet's model for a message: its event, then the sender's ID and shown name. `nil` hides "Report…".
    public internal(set) var makeReport: (@MainActor (EventID, _ senderID: String?, _ senderName: String?) -> ReportModel)?

    /// The report model for another person's message, or `nil` for your own, an unsent one, or when reporting isn't wired.
    public func reportModel(for row: TimelineRow) -> ReportModel? {
        guard let makeReport, canReport(row), let eventID = row.eventID else { return nil }
        return makeReport(eventID, row.senderID ?? row.source?.sender, row.sender)
    }

    /// Whether "Report…" is offered for `row`: another person's sent message, with reporting wired. Builds nothing.
    public func canReport(_ row: TimelineRow) -> Bool {
        makeReport != nil && !row.isOwn && row.style != .ownMessage && row.eventID != nil
    }

    var reportedOwn: EventID?
    var dwellTask: Task<Void, Never>?
    var pendingCandidate: EventID?
    let readThrough: (@Sendable () async -> Date?)?
    /// Event IDs currently pinned in the room (`m.room.pinned_events`).
    public internal(set) var pinnedEventIDs: [EventID] = []

    /// How long an event must stay visible before it counts as seen.
    public static let seenDwell: Duration = .milliseconds(500)

    /// - Parameters:
    ///   - drafts: when given together with `room`, the unsent text is kept per room.
    ///   - images: prepares picked photos for sending; without it the composer offers no photo button.
    ///   - lifecycle: the room's state (upgraded, left, banned, asked to join) and encryption; without it both stay unknown.
    ///   - receipts: when given together with `room`, the newest visible confirmed event is reported as read.
    public init(
        coordinator: TimelineCoordinator, media: MediaLoader? = nil, previewsAllowed: (@Sendable () async -> Bool)? = nil, receipts: ReadReceiptCoordinator? = nil, room: RoomID? = nil,
        drafts: DraftCoordinator? = nil, images: (any ImagePreparing)? = nil, videos: (any VideoPreparing)? = nil, readThrough: (@Sendable () async -> Date?)? = nil, dwell: Duration = TimelineViewModel.seenDwell, sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        locale: Locale = .current, timeZone: TimeZone = .current,
        now: @escaping @Sendable () -> Date = { Date() },
        audioPlayer: AudioPlaybackController? = nil,
        lifecycle: TimelineLifecycleModel? = nil,
        dependencies: TimelineDependencies? = nil
    ) {
        self.coordinator = coordinator
        navigation = TimelineNavigationModel(coordinator: coordinator)
        self.lifecycle = lifecycle ?? TimelineLifecycleModel()
        interactive = TimelineInteractiveModel(
            messages: InteractiveMessageCoordinator(session: { [coordinator] () async throws(HaloError) in try await coordinator.sendingSession() }),
            now: now)
        reminders = TimelineReminderModel(room: room, threadRoot: coordinator.threadRoot, now: now)
        scheduling = TimelineScheduleModel(room: coordinator.threadRoot == nil ? room : nil, now: now)
        let mediaState = TimelineMediaModel(media: media, audioPlayer: audioPlayer)
        self.mediaState = mediaState
        let transcripts = TimelineTranscriptModel(room: room, media: mediaState)
        self.transcripts = transcripts
        translations = TimelineTranslationModel(transcripts: transcripts)
        liveLocationCoordinator = LiveLocationCoordinator(now: now)
        self.media = media
        self.previewsAllowed = previewsAllowed
        self.receipts = receipts
        self.room = room
        self.drafts = drafts
        self.imagePreparer = images
        self.videoPreparer = videos
        self.readThrough = readThrough
        self.dwell = dwell
        self.sleep = sleep
        self.now = now
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        dateFormatter = formatter
        let time = DateFormatter()
        time.locale = locale
        time.timeZone = timeZone
        time.dateStyle = .none
        time.timeStyle = .short
        timeFormatter = time
        let edit = DateFormatter()
        edit.locale = time.locale
        edit.timeZone = time.timeZone
        edit.dateStyle = .medium
        edit.timeStyle = .short
        editTimeFormatter = edit
        let info = DateFormatter()
        info.locale = time.locale
        info.timeZone = time.timeZone
        info.dateStyle = .medium
        info.timeStyle = .medium
        infoTimeFormatter = info
        composer.onDraftEdited = { [weak self] text, hasMention in
            guard let self else { return }
            self.saveDraft()
            if hasMention { self.loadMembersIfNeeded() }
            if text.contains(":") { self.loadEmoticonsIfNeeded() }
            let isTyping = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if self.sendsTypingNotices() {
                Task { [coordinator = self.coordinator] in await coordinator.setTyping(isTyping) }
            } else if !isTyping {
                // If disabled mid-draft, still clear any typing notice already sent; no-op when none was sent.
                Task { [coordinator = self.coordinator] in await coordinator.setTyping(false) }
            }
        }
        navigation.content = { [weak self] in self?.content ?? .opening }
        navigation.onPlaced = { [weak self] in self?.reevaluateSeen() }
        navigation.onShow = { [weak self] rowID in
            guard let self, let entry = self.entries.last(where: { $0.contains(rowID: rowID) }), entry.isStack else { return }
            self.photoStacks.open(rowID, in: entry.rows)
        }
        configureSelection()
        if let dependencies { use(dependencies) }
    }

    private func use(_ dependencies: TimelineDependencies) {
        interactive.ownUserID = dependencies.ownUserID
        interactive.customEffects = dependencies.customEffects
        preferences = dependencies.preferences
        linkPreviews = dependencies.linkPreviews
        sendsTypingNotices = dependencies.sendsTypingNotices
        makeReport = dependencies.makeReport
        forwarder = dependencies.forwarder
        loadForwardTargets = dependencies.loadForwardTargets
        reminders.use(dependencies.reminders)
        scheduling.use(dependencies.scheduling)
        transcripts.use(dependencies.transcripts)
        translations.use(dependencies.translations)
        stickers = dependencies.stickers
        emojiStatuses = dependencies.emojiStatuses
        encryption = dependencies.encryption
    }

    /// Wires multi-select to this timeline: its rows, the room's redaction power levels, and one redaction at a time.
    private func configureSelection() {
        selection.rows = { [weak self] in
            guard let self, case .live(let rows, _, _, _) = self.content else { return [] }
            return rows
        }
        selection.loadPermissions = { [weak self] in
            guard let coordinator = self?.coordinator, let session = try? await coordinator.openSession() else { return .ownOnly }  // best-effort: a read; without it only own messages are offered
            return await session.redactionPermissions()
        }
        selection.deleteEvent = { [weak self] id throws(HaloError) in
            guard let self else { throw .cancelled }
            try await self.coordinator.openSession().delete(event: id)
        }
        selection.forwardingAvailable = { [weak self] in self?.canForward ?? false }
        selection.makeForwardModel = { [weak self] payloads in
            guard let self, !payloads.isEmpty, let forwarder = self.forwarder, let load = self.loadForwardTargets else { return nil }
            return ForwardViewModel(payloads: payloads, forwarder: forwarder, loadTargets: load)
        }
    }

    /// Exact date and time with seconds for Message Info and read-receipt timestamps.
    public func formatInfoTimestamp(_ date: Date) -> String {
        infoTimeFormatter.string(from: date)
    }

    isolated deinit {
        observation?.cancel()
        encryptionObservation?.cancel()
        dwellTask?.cancel()
    }

    // MARK: Read receipts

    /// The view reports a confirmed row entering or leaving the visible part of the list.
    public func rowVisibility(_ row: TimelineRow, isVisible: Bool) {
        guard let id = row.eventID else { return }
        readTracker.setVisible(id, isVisible: isVisible)
        reevaluateSeen()
    }

    /// The view reports a list item entering, leaving or changing in the visible part of the list. Every photo of a stack counts:
    /// a receipt covers all messages up to it, so counting only the open photo would keep a chat unread that shows its newest message.
    func entryVisibility(_ entry: TimelineEntry, isVisible: Bool) {
        let before = Set(shownEvents[entry.id] ?? [])
        let now = isVisible ? Set(entry.rows.compactMap(\.eventID)) : []
        shownEvents[entry.id] = now.isEmpty ? nil : now
        // A stack whose first photo changes becomes a new list item, and the old one may report leaving after it.
        let elsewhere = shownEvents.values.reduce(into: Set<EventID>()) { $0.formUnion($1) }
        for id in before.subtracting(elsewhere) { readTracker.setVisible(id, isVisible: false) }
        for id in now { readTracker.setVisible(id, isVisible: true) }
        reevaluateSeen()
    }

    /// `false` while the app isn't active or the room isn't the top-most screen; nothing is reported then.
    public func setActive(_ active: Bool) {
        isActive = active
        scheduling.setReading(active && isPresented)
        reevaluateSeen()
        clearMarkedUnreadIfVisible()
    }

    /// Opening a room clears `m.marked_unread` once the room is visible, once per opening of the screen.
    func clearMarkedUnreadIfVisible() {
        guard isActive, isPresented, !clearedMarkedUnread, observation != nil, let receipts, let room else { return }
        clearedMarkedUnread = true
        Task { await receipts.roomOpened(room) }
    }

    func reevaluateSeen() {
        guard receipts != nil, room != nil, !navigation.holdsReceipts else { return }
        let candidate = readTracker.candidate(isActive: isActive && isPresented)
        guard candidate?.event != pendingCandidate else { return }
        pendingCandidate = candidate?.event
        dwellTask?.cancel()
        dwellTask = nil
        guard let candidate, let receipts, let room else { return }
        let coordinator = coordinator
        dwellTask = Task { [weak self, dwell, sleep] in
            do { try await sleep(dwell) } catch { return }
            guard !Task.isCancelled else { return }
            // When the user has viewed the newest visible row at the tail, cover any trailing hidden event (such as an
            // encrypted poll vote) by targeting `Timeline.latestEventId()`.
            let targetEvent: EventID
            if candidate.isAtTail, let latest = await coordinator.latestEventID() {
                targetEvent = latest
            } else {
                targetEvent = candidate.event
            }
            self?.readTracker.markReported(candidate.event)
            await receipts.reportSeen(
                room: room, event: targetEvent, timestamp: candidate.timestamp,
                advancesOrder: candidate.advancesOrder || targetEvent != candidate.event)
        }
    }

    /// Opens the timeline and follows it. Call when the screen appears. A start already under way (`startAhead`) is awaited, not
    /// repeated.
    public func start() async {
        if let starting {
            await starting.value
            return
        }
        guard observation == nil else { return }
        emojiStatuses?.askAgain()
        loadEmoticonsIfNeeded()
        let task = Task { await opening() }
        starting = task
        await task.value
        starting = nil
    }

    /// The start under way, so a second caller waits for it instead of opening the timeline twice.
    var starting: Task<Void, Never>?
    /// Told once each when a screen shown now would draw the room at once (`canShow`).
    var showableWaiters: [@MainActor () -> Void] = []

    /// A screen shown now would draw rows at the place it lands, or the failure, on its first frame.
    public var canShow: Bool {
        if case .failed = content { return true }
        return navigation.landed
    }

    /// Calls `action` once `canShow` holds (at once if it does now).
    func whenShowable(_ action: @escaping @MainActor () -> Void) {
        if canShow { action() } else { showableWaiters.append(action) }
    }

    func noteIfShowable() {
        guard canShow, !showableWaiters.isEmpty else { return }
        let waiting = showableWaiters
        showableWaiters = []
        for action in waiting { action() }
    }
    /// `present()` ran: a start ahead that only runs afterwards must not hide the screen's model again.
    var wasPresented = false

    private func opening() async {
        // The saved draft is not needed to show messages: restore it while the timeline opens.
        let draftRestored = Task { await restoreDraft() }
        navigation.readThroughAtOpen = await readThrough?()
        if let previewsAllowed { mediaState.previewsHidden = await !previewsAllowed() }
        navigation.reset()
        // A `stop()` that came while this was waiting cancels the start: nothing is followed or opened for a closed screen.
        guard !Task.isCancelled else { return await draftRestored.value }
        await followEncryption()
        let statuses = await coordinator.statuses()
        guard !Task.isCancelled else {
            encryptionObservation?.cancel()
            return await draftRestored.value
        }
        observation = Task { [weak self] in
            for await status in statuses { self?.apply(status) }
        }
        await coordinator.open()
        pinnedEventIDs = await coordinator.pinnedEventIDs()
        await draftRestored.value
        clearMarkedUnreadIfVisible()
    }

    /// The status is read once before the first rows, so they don't appear with one explanation and change to another.
    private func followEncryption() async {
        guard let encryption else { return }
        noteEncryption(await encryption.snapshot.status)
        let snapshots = await encryption.snapshots()
        encryptionObservation?.cancel()
        encryptionObservation = Task { [weak self] in
            for await snapshot in snapshots { self?.noteEncryption(snapshot.status) }
        }
    }

    /// Opens the timeline before its screen exists: the screen pushed later shows rows on its first frame. Until
    /// `present()` the model reports nothing about what was read; the draft is only read, never written.
    public func startAhead() async {
        guard observation == nil, starting == nil else { return }
        if !wasPresented { isPresented = false }
        await start()
    }

    /// The screen of a model started ahead is shown: from now on it is an opened room. It lands at the newest row, and
    /// what may have changed while it waited (the read position, the preview setting) is read again.
    public func present() {
        wasPresented = true
        guard !isPresented else { return }
        isPresented = true
        scheduling.setReading(isActive)
        let presented = onPresented
        onPresented = nil
        presented?()
        navigation.landAgain()
        if !navigation.isFocused { reportOwnMessage(lastItems) }
        reevaluateSeen()
        clearMarkedUnreadIfVisible()
        Task { [weak self] in await self?.refreshAfterPresenting() }
    }

    private func refreshAfterPresenting() async {
        let position = await readThrough?()
        navigation.updateReadPosition(position, items: lastItems)
        if let previewsAllowed { mediaState.previewsHidden = await !previewsAllowed() }
    }

    func restoreDraft() async {
        guard let drafts, let room else { return }
        let text = await drafts.draft(for: room)
        composer.applyRestoredDraft(text)
    }

    func saveDraft() {
        guard let drafts, let room else { return }
        let text = composer.draft
        Task { await drafts.save(text, for: room) }
    }

    /// Closes the timeline. Call when the screen disappears. A start still under way is cancelled and waited for first, so it
    /// can't open the timeline again after this closed it.
    public func stop() async {
        if let starting {
            starting.cancel()
            await starting.value
        }
        mediaState.stop()
        composer.removePendingVideos()
        observation?.cancel()
        observation = nil
        encryptionObservation?.cancel()
        clearedMarkedUnread = false
        await coordinator.close()
    }

    /// Another page covers the open chat: nothing plays, counts as seen or shows as typing behind it, but the timeline and the
    /// reader's place stay.
    public func cover() {
        setActive(false)
        mediaState.stop()
        Task { await coordinator.setTyping(false) }
    }

    public func retry() async {
        await stop()
        await start()
    }

    /// The ids of the list items shown, oldest first.
    var entryIDs: [String] { entries.map(\.id) }

    /// The list item that holds a row: what the list can scroll to. Searched from the end, where most targets are.
    func entryID(ofRow rowID: String) -> String {
        entries.last { $0.contains(rowID: rowID) }?.id ?? rowID
    }

    /// The id of the newest row on screen, or `nil` while there are none.
    public var lastRowID: String? {
        content.lastRowID
    }

    // MARK: Polls and edit history
    var readerProfiles: [UserID: (name: String?, avatar: MediaRef?)] = [:]
    public internal(set) var editHistory: EditHistoryState?
    /// Poll votes sent by this device and waiting for the server echo.
    public internal(set) var pendingPollVotes: [EventID: [String]] = [:]
    /// Own polls whose `m.poll.end` is waiting for server confirmation.
    public internal(set) var endingPolls: Set<EventID> = []
    /// Per-poll inline error message when a vote or end fails.
    public internal(set) var pollErrors: [EventID: String] = [:]
}
