import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Where the reader is in an open timeline: the row it lands on, the unread marker, whether the newest message is in view and
/// how many arrived below it, and jumping to a message that may not be loaded.
///
/// What was read is decided elsewhere (`TimelineViewModel.reevaluateSeen`); this model only says when rows on screen don't
/// count (`holdsReceipts`) and when to look again (`onPlaced`).
@MainActor @Observable
public final class TimelineNavigationModel {
    private let coordinator: TimelineCoordinator
    /// The timeline's current content (set by `TimelineViewModel`).
    @ObservationIgnored var content: () -> TimelineViewModel.Content = { .opening }
    /// The timeline opened at a specific message has reached it, or given up: what is on screen counts as read from now on.
    @ObservationIgnored var onPlaced: () -> Void = {}
    /// A jump is about to show this row.
    @ObservationIgnored var onShow: (String) -> Void = { _ in }

    init(coordinator: TimelineCoordinator) {
        self.coordinator = coordinator
    }

    // MARK: Landing

    /// The time up to which the user had read the room when it was opened (nil: unknown).
    var readThroughAtOpen: Date?
    /// The timeline has rows and knows where to show them.
    public private(set) var landed = false
    /// Pages loaded at open to find a message when the loaded history holds only room events (a join): without it a room
    /// whose newest events are state events never lands, and history only loads after landing.
    private var openingPages = 0
    static let maxOpeningPages = 10
    /// The row to bring to the bottom of the screen once, right after the timeline first shows items (the newest).
    public private(set) var landingRow: String?
    /// The first message that was unread when the room was opened: the "Jump to unread" pill leads back to it for as
    /// long as the room stays open (the SDK's own "New messages" row moves with the fully-read marker). `nil` when nothing was unread or the position is unknown.
    public private(set) var unreadMarkerID: String?
    /// The message to scroll to once the timeline has landed (set by whoever opens the room at a specific event, e.g. Activity).
    public var initialEvent: EventID?
    /// The reader came from a notification, straight to the new message: a "New messages" line above it says nothing more.
    private(set) var cameForNewMessage = false
    /// How long sync gets to bring a notification's message, in steps of 10 ms. A phone just woken needs a few seconds.
    private static let arrivalSteps = 400
    /// Opened at an older message: what is on screen until the jump is done was not chosen by the reader.
    private var receiptsWait = false
    /// Nothing on screen counts as read: an excerpt around an older message, or the jump to `initialEvent` isn't done.
    var holdsReceipts: Bool { isFocused || receiptsWait }

    /// The timeline is about to open, or open again.
    func reset() {
        landed = false
        receiptsWait = initialEvent != nil
        isFocused = false
        openingPages = 0
        landingRow = nil
        unreadMarkerID = nil
        isAtBottom = true
        newSinceDetached = 0
        trackedTailID = nil
    }

    /// A timeline started ahead of its screen is shown: it lands at the row that is the newest now.
    func landAgain() {
        guard landed, !isFocused, let newest = content().lastRowID else { return }
        landingRow = newest
        trackedTailID = newest
        isAtBottom = true
        newSinceDetached = 0
    }

    /// The read position was read again when a timeline started ahead was shown.
    func updateReadPosition(_ position: Date?, items: [TimelineItem]) {
        readThroughAtOpen = position
        if landed, !isFocused { unreadMarkerID = Self.firstUnreadItemID(items, readThrough: position) }
    }

    /// A snapshot arrived. Call before anything asks `isFocused` or `holdsReceipts` about it.
    func noteFocus(of snapshot: TimelineCoordinator.Snapshot) {
        isFocused = snapshot.focus != nil
        focusReachedEnd = snapshot.reachedEnd
    }

    /// Places the reader for the rows of a new snapshot: lands once there is something to land on, then counts what arrives.
    func place(_ rows: [TimelineRow], of snapshot: TimelineCoordinator.Snapshot, hasMessage: Bool) {
        // Wait until there is something to land on: a message, or the whole (message-less) history. The first snapshots of a
        // freshly opened room hold only the start marker and state events.
        if isFocused {
            landed = true
            trackedTailID = rows.last?.id
        } else if !landed, !rows.isEmpty, hasMessage || (snapshot.reachedStart && !snapshot.isPaginating) {
            landed = true
            trackedTailID = rows.last?.id
            // Always open at the newest message; the first unread one stays marked, and the "Jump to unread" pill
            // takes the reader up to it.
            landingRow = rows.last?.id
            if let unread = Self.firstUnreadItemID(snapshot.items, readThrough: readThroughAtOpen) {
                unreadMarkerID = unread
            }
        } else {
            updateDetachedCount(for: rows)
            if !landed, !snapshot.reachedStart, !snapshot.isPaginating, snapshot.paginationError == nil,
               openingPages < Self.maxOpeningPages {
                openingPages += 1
                Task { await coordinator.paginateBackwards() }
            }
        }
    }

    /// The view has scrolled to the landing row.
    public func landingShown() {
        landingRow = nil
        // Opened at a specific message (Activity → task): go there once the opening scroll is done.
        if let target = initialEvent {
            initialEvent = nil
            Task {
                if cameForNewMessage { await arrival(of: target) }
                await jump(toEvent: target)
                onPlaced()
            }
        }
    }

    /// The first message from someone else newer than `readThrough`; `nil` when
    /// the read position is unknown or nothing is unread, in which case the timeline stays at the bottom.
    nonisolated static func firstUnreadItemID(_ items: [TimelineItem], readThrough: Date?) -> String? {
        guard let readThrough else { return nil }
        for item in items {
            guard case .event(let event) = item.content, !event.isOwn, event.timestamp > readThrough,
                  !event.isInteractiveUpdate else { continue }  // an update has no row to mark (ADR-0028)
            switch event.kind {
            case .text, .notice, .emote, .media, .sticker, .location, .poll: return item.id.rawValue
            default: continue
            }
        }
        return nil
    }

    // MARK: The newest message

    /// `true` while the newest row is in view; `false` when the user scrolled up to read history.
    public private(set) var isAtBottom = true
    /// Number of incoming messages appended while the user is scrolled up (`!isAtBottom`). Cleared on returning to the bottom.
    public private(set) var newSinceDetached = 0
    private var trackedTailID: String?

    /// Whether to offer the way down to the newest message. `bottomVisible`: the end of the list is on screen.
    func offersNewest(bottomVisible: Bool) -> Bool {
        // The list is being placed at its end: what it measures meanwhile is not the reader scrolling away.
        guard landingRow == nil else { return false }
        let last = content().lastRowID
        if let highlightedRowID, highlightedRowID == last { return false }
        if !isAtBottom || !bottomVisible { return true }
        // The end of an excerpt is usually not the newest message, unless the message jumped to is that end: an excerpt
        // reaches well past its message when newer ones exist.
        return isFocused && jumpedRowID != last
    }

    /// Reports whether the newest row is currently visible (Detached state and "↓ N new" pill).
    public func setAtBottom(_ atBottom: Bool) {
        isAtBottom = atBottom
        if atBottom { reachedBottomWhileFocused() }
        if atBottom {
            newSinceDetached = 0
            trackedTailID = content().lastRowID
        } else if trackedTailID == nil {
            trackedTailID = content().lastRowID
        }
    }

    /// Counts incoming messages appended after `trackedTailID` while scrolled up; ignores back-pagination and edits.
    private func updateDetachedCount(for rows: [TimelineRow]) {
        guard landed else {
            trackedTailID = rows.last?.id
            return
        }
        guard !isAtBottom else {
            newSinceDetached = 0
            trackedTailID = rows.last?.id
            return
        }
        let tail = rows.last?.id
        guard tail != trackedTailID else { return }
        if let prev = trackedTailID, let idx = rows.lastIndex(where: { $0.id == prev }) {
            let added = rows[(idx + 1)...].filter { row in
                !row.isOwn && [.message, .notice, .emote, .placeholder].contains(row.style)
            }.count
            newSinceDetached += added
        }
        trackedTailID = tail
    }

    // MARK: Jumping

    /// Set by a jump; the view scrolls to this row and clears it with `jumpHandled`.
    public private(set) var jumpRequest: String?
    /// The row a jump just landed on; shown highlighted until `clearHighlight`.
    public private(set) var highlightedRowID: String?
    /// The row of the last jump; outlives its highlight.
    private var jumpedRowID: String?
    /// `true` while the timeline shows the messages around an older one; nothing is marked as read then.
    public private(set) var isFocused = false
    /// A message outside the loaded ones is being looked up.
    public private(set) var isJumping = false
    /// Why a jump failed, until dismissed.
    public private(set) var jumpError: String?
    private(set) var focusReachedEnd = false

    /// Older history waits while a jump is being shown, and at the end of an excerpt, which is about to go on to newer
    /// messages or the live chat. An excerpt around the newest message is about one screen tall: what loaded above it pushed
    /// that message away, and the chat then stayed among the older ones.
    var holdsHistory: Bool { isJumping || jumpRequest != nil || highlightedRowID != nil || (isFocused && isAtBottom) }

    public func jumpHandled() { jumpRequest = nil }

    public func clearHighlight() {
        highlightedRowID = nil
        // The list came to rest at its end while the highlight held this back, and no further scroll will report it.
        if isAtBottom { reachedBottomWhileFocused() }
    }

    public func dismissJumpError() { jumpError = nil }

    /// How many pages of history a reply jump may load to find its original.
    static let maxJumpPages = 10

    /// Scrolls to the message `row` replies to. When it isn't loaded yet, older pages are loaded one at a time
    /// (up to `maxJumpPages`) until it appears. Returns `false` when it wasn't found (deleted, too far back, or the load failed).
    @discardableResult
    public func jumpToReplyOriginal(from row: TimelineRow) async -> Bool {
        guard let target = row.reply?.eventID else { return false }
        return await jump(toEvent: target)
    }

    /// Goes to `target` now, or as soon as the timeline is placed: one that is still opening (Halo started again on this
    /// chat) has nothing to jump in, and its opening scroll would undo the jump.
    /// `isNew`: a push named it, often before sync brought it; it gets a moment to arrive, so that the chat stays the live one.
    public func goTo(_ target: EventID, isNew: Bool = false) async {
        if isNew { cameForNewMessage = true }
        guard landed, landingRow == nil else {
            initialEvent = target
            receiptsWait = true
            return
        }
        if isNew { await arrival(of: target) }
        await jump(toEvent: target)
        onPlaced()
    }

    private func arrival(of target: EventID) async {
        for _ in 0..<Self.arrivalSteps {
            if isFocused || isLoaded(target) { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func isLoaded(_ target: EventID) -> Bool {
        guard case .live(let rows, _, _, _) = content() else { return false }
        return rows.contains { $0.eventID == target }
    }

    /// Scrolls to the message with `target` and tints it. When it isn't loaded, the timeline is opened around it; where that isn't
    /// possible (a thread, no network) older pages are loaded instead (up to `maxJumpPages`). `false`, with `jumpError`, when it isn't found.
    @discardableResult
    public func jump(toEvent target: EventID) async -> Bool {
        defer { receiptsWait = false }
        if show(target) { return true }
        guard case .live = content() else { return false }
        isJumping = true
        defer { isJumping = false }
        do {
            try await coordinator.focus(on: target)
            // Its items reach `content` a moment later.
            for _ in 0..<200 {
                if show(target) { return true }
                try? await Task.sleep(for: .milliseconds(10))
            }
            await coordinator.returnToLive()
            jumpError = String(localized: "That message can't be shown.", bundle: .module)
            return false
        } catch {
            if error == .notFound || error == .forbidden {
                jumpError = String(localized: "That message isn't available any more.", bundle: .module)
                return false
            }
            if await page(to: target) { return true }
            if case .unsupported = error { return false }
            jumpError = String(localized: "That message isn't on this device, and the server can't be reached.", bundle: .module)
            return false
        }
    }

    private func show(_ target: EventID) -> Bool {
        guard case .live(let rows, _, _, _) = content(), let row = rows.first(where: { $0.eventID == target }) else { return false }
        onShow(row.id)
        jumpRequest = row.id
        highlightedRowID = row.id
        jumpedRowID = row.id
        return true
    }

    private func page(to target: EventID) async -> Bool {
        for _ in 0...Self.maxJumpPages {
            if show(target) { return true }
            guard case .live(let rows, _, let canLoadEarlier, _) = content(), canLoadEarlier else { return false }
            let before = rows.count
            await coordinator.paginateBackwards()
            // The page's diffs reach `content` a moment after the load returns.
            for _ in 0..<5_000 {
                if case .live(let now, false, _, _) = content(), now.count != before { break }
                if case .live(_, false, false, _) = content() { break }
                await Task.yield()
            }
        }
        return false
    }

    /// Back to the newest messages, landing there like a newly opened room.
    public func returnToNewest() async {
        guard isFocused else { return }
        landed = false
        landingRow = nil
        isAtBottom = true
        newSinceDetached = 0
        await coordinator.returnToLive()
    }

    /// The end of the loaded messages is on screen: newer ones follow, and after the last one the live timeline.
    private func reachedBottomWhileFocused() {
        // Not while the list is still being placed at the message that was jumped to.
        guard isFocused, !isJumping, jumpRequest == nil, highlightedRowID == nil else { return }
        // Read now, not in the task: rows that another report loads meanwhile must not count as already reached.
        let atEnd = focusReachedEnd, tail = content().lastRowID
        Task {
            if !atEnd {
                await coordinator.paginateForwards()
                // New rows reach `content` a moment after the load returns, and the reader goes on through them.
                for _ in 0..<30 {
                    guard content().lastRowID == tail else { return }
                    try? await Task.sleep(for: .milliseconds(10))
                }
                // An empty last page moves nothing on screen, so nothing else would notice that this is the end.
                guard focusReachedEnd, isAtBottom, !isJumping, jumpRequest == nil, highlightedRowID == nil else { return }
            }
            await returnToNewest()
        }
    }
}
