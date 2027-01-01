#if canImport(SwiftUI)
import CoreLocation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif
import PhotosUI

public struct TimelineView: View {
    private let model: TimelineViewModel
    private let roomSearch: RoomSearchViewModel?
    private let stickerPanel: (@MainActor () -> AnyView)?
    private let gifPanel: (@MainActor () -> AnyView)?
    private let lifeShare: LifeSharePanel?
    private let cardDesigner: CardDesignerPanel?
    private let onOpenCardCollection: (@MainActor () -> Void)?
    private let onOpenThread: (@MainActor (EventID) -> Void)?
    private let onOpenThreadMessage: (@MainActor (EventID, EventID) -> Void)?
    private let onSaveAsSticker: (@MainActor (Data, String) -> Void)?
    private let onOpenSuccessor: (@MainActor (RoomID) -> Void)?
    private let onRoomClosed: (@MainActor () -> Void)?
    private let onFirstRows: (@MainActor () -> Void)?
    private let onRowsDrawn: (@MainActor () -> Void)?
    private let backdrop: RoomBackdrop?
    private let showsPinnedBanner: Bool
    private let dashboard: RoomDashboardModel?
    private let onOpenDashboard: (@MainActor () -> Void)?
    private let isCovered: Bool
    private let staysOpen: @MainActor () -> Bool
    /// How long the landing check waits for the first layout, and between its two looks at the newest row (previously 80 and
    /// 60 ms, about the whole of the ~150 ms between the push and the room appearing). Each is about a frame or two: the list has
    /// already opened at the bottom (`defaultScrollAnchor`), so the second look only guards against row heights settling.
    static let firstLayoutWait = 16
    static let confirmationGap = 32
    /// Keyboard vs. Halo's panels under the composer.
    @State private var input = ComposerInputController()
    @State private var choosingFile = false
    @State private var viewerPhoto: TimelineViewModel.PhotoViewerItem?
    @State private var showingPinnedMessages = false
    @State private var activePinIndex = 0
    @State private var headerVisible = false
    /// The newest row the list already followed: shown again after a covering page, the chat must not scroll to it once more.
    @State private var followedTail: String?
    /// Where the reader was when a page covered the chat; `nil` while the chat is on top or shows its newest message.
    @State private var heldPlace: HeldPlace?
    /// History is only loaded after the opening scroll: rows prepended before it would push the landing row out of place.
    @State private var landed = false
    /// Whether the unread marker row and the newest row are on screen (the marker is above the viewport when it isn't, and the newest is).
    /// Off screen until the marker row reports itself visible: a lazy list never lays out a row it lands far below, so that
    /// row never reports going away either (with `true` here the pill never showed after 40 unread messages).
    @State private var markerVisible = UnreadPill.markerOnScreenAtOpen
    @State private var bottomVisible = false
    /// The last measured distance to the end; a reference, so scrolling doesn't redraw the chat for it.
    @State private var measuredGap = MeasuredGap()
    /// The list follows its newest row (also when older history arrives above it) until the user scrolls away themselves.
    @State private var bottomFollow = BottomFollowState()
    /// In-flight programmatic jump-to-bottom task, cancelled on user touch or conflicting jump.
    @State private var jumpToBottomTask: Task<Void, Never>?
    /// Short follow-up re-anchoring task after history prepends so lazy row height layout doesn't jump to the top.
    @State private var prependAnchorTask: Task<Void, Never>?
    /// The list is drawn once it has been placed at the newest row (a frame or two), so it never shows its top first and then
    /// jumps. No spinner: a short fallback timer shows it anyway if that never happens.
    @State private var listPlaced = false
    /// A short list whose messages are already there when it first appears is drawn at once: `defaultScrollAnchor`
    /// opens it at the bottom and there are too few rows for their estimated heights to move it. Kept once set.
    @State private var revealedAtOnce = false
    static let immediateRevealRows = 40
    /// The list is being scrolled (a drag, a fling, an animated scroll): it is not following the newest row then.
    @State private var scrollMoving = false
    /// The user's finger is actively dragging the list (never re-anchor mid-drag).
    @State private var scrollInteracting = false
    #if canImport(UIKit)
    /// The list's scroll view, moved by `ViewportEdgeFollow` while scrolled up.
    @State private var scrollHandle = TimelineScrollViewHandle()
    #endif
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.haloTrailingCardWidth) private var trailingCardWidth
    @Environment(\.haloPaper) private var paper
    @State private var pageWidth: CGFloat = 0
    /// Extra top content margin that keeps a short room anchored just above the composer.
    @State private var shortRoomTopMargin: Double = 0
    /// Recent short-room margin changes, to stop a layout loop instead of freezing (`ShortRoomAlignment`).
    @State private var marginBudget = ShortRoomAlignment.ChangeBudget()
    /// Automatic history paging only runs with the newest row on screen (a short room that needs filling) or once the user has
    /// scrolled; right after history lands above the newest row the "Load earlier" row is briefly visible and paging then would
    /// move the content again.
    private var pagingAllowed: Bool { bottomVisible || !bottomFollow.pinnedToBottom }

    @Environment(\.scenePhase) private var scenePhase

    /// - Parameter stickerPanel: the Stickers tab of the expression panel for this room, made by the composition root (a
    ///   feature never imports another feature). Without it the panel has no Stickers tab.
    /// - Parameter gifPanel: the GIFs tab (KLIPY); without it the panel has no GIFs tab.
    /// - Parameter lifeShare: LifeShare for this room, one signal at a time, in the attachment panel's Share tab; `close`
    ///   closes the panel after a share. Without it the Share tab offers location only.
    /// - Parameter cardDesigner: the Card Designer for this room, opened from the attachment panel's More tab (ADR-0030); `close`
    ///   closes the sheet and the panel after a card was queued. Without it the More tab has no Give section.
    /// - Parameter onOpenCardCollection: opens the Card Collection from a card's "View in Collection".
    /// - Parameter onFirstRows: the rows are visible at the newest message for the first time (`room-open` signpost).
    /// - Parameter onRowsDrawn: the list draws rows for the first time, before its landing is confirmed (`room-first-rows` signpost).
    /// - Parameter backdrop: what the person chose to see behind this chat; `nil` is the plain background.
    /// - Parameter dashboard: what is still open in this chat, for the pill at the top; followed from the first rows on.
    /// - Parameter onOpenDashboard: opens the whole dashboard from the pill.
    /// - Parameter isCovered: a pushed page is over this chat, or about to be.
    /// - Parameter staysOpen: asked when the screen disappears: `true` while the chat is only covered by a pushed page. The
    ///   timeline then stays open so the reader comes back to the same place, and the caller closes it if the chat goes away
    ///   while covered (`CoveredTimelines`).
    /// - Parameter onOpenThread: opens a focused thread sheet for the chosen root event.
    public init(
        model: TimelineViewModel,
        roomSearch: RoomSearchViewModel? = nil,
        stickerPanel: (@MainActor () -> AnyView)? = nil,
        gifPanel: (@MainActor () -> AnyView)? = nil,
        lifeShare: LifeSharePanel? = nil,
        cardDesigner: CardDesignerPanel? = nil,
        onOpenCardCollection: (@MainActor () -> Void)? = nil,
        onOpenThread: (@MainActor (EventID) -> Void)? = nil,
        onOpenThreadMessage: (@MainActor (EventID, EventID) -> Void)? = nil,
        onSaveAsSticker: (@MainActor (Data, String) -> Void)? = nil,
        onOpenSuccessor: (@MainActor (RoomID) -> Void)? = nil,
        onRoomClosed: (@MainActor () -> Void)? = nil,
        onFirstRows: (@MainActor () -> Void)? = nil,
        onRowsDrawn: (@MainActor () -> Void)? = nil,
        backdrop: RoomBackdrop? = nil,
        showsPinnedBanner: Bool = true,
        dashboard: RoomDashboardModel? = nil,
        onOpenDashboard: (@MainActor () -> Void)? = nil,
        isCovered: Bool = false,
        staysOpen: @escaping @MainActor () -> Bool = { false }
    ) {
        self.model = model
        self.roomSearch = roomSearch
        self.stickerPanel = stickerPanel
        self.gifPanel = gifPanel
        self.lifeShare = lifeShare
        self.cardDesigner = cardDesigner
        self.onOpenCardCollection = onOpenCardCollection
        self.onOpenThread = onOpenThread
        self.onOpenThreadMessage = onOpenThreadMessage
        self.onSaveAsSticker = onSaveAsSticker
        self.onOpenSuccessor = onOpenSuccessor
        self.onRoomClosed = onRoomClosed
        self.onFirstRows = onFirstRows
        self.onRowsDrawn = onRowsDrawn
        self.backdrop = backdrop
        self.showsPinnedBanner = showsPinnedBanner
        self.dashboard = dashboard
        self.onOpenDashboard = onOpenDashboard
        self.isCovered = isCovered
        self.staysOpen = staysOpen
    }

    public var body: some View {
        bodyContent
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
            .haloRoomBackdrop(backdrop)
            .modifier(TimelineDropModifier(model: model))
    }

    /// The list shows a page behind it instead of the system's own: a picture, or Paper, whose dark page isn't the system's pure
    /// black beside the sidebar's softer one.
    private var drawsPage: Bool { backdrop != nil || paper }

    /// The room has what it lands on and few enough rows to show them at once (see `revealedAtOnce`).
    private func startsPlaced(_ rows: [TimelineRow]) -> Bool {
        model.navigation.landed && !model.navigation.isFocused && !rows.isEmpty && rows.count <= Self.immediateRevealRows
    }

    private var bodyContent: some View {
        Group {
            switch model.content {
            case .opening:
                // No skeleton/spinner on a fast cached open: only a slow open (> 1 s) shows the timeline skeleton.
                DelayedLoadingState()
            case .failed(let message):
                ErrorState(title: String(localized: "Couldn't open room", bundle: .module), message: message) {
                    Task { await model.retry() }
                }
            case .live(let rows, let isPaginating, let canLoadEarlier, let paginationError):
                ScrollViewReader { proxy in
                List {
                    if canLoadEarlier {
                        Group {
                            if isPaginating {
                                HStack {
                                    Spacer()
                                    ProgressView()
                                        .accessibilityLabel(String(localized: "Loading earlier messages", bundle: .module))
                                    Spacer()
                                }
                            } else if let paginationError {
                                ErrorState(
                                    layout: .inline,
                                    title: String(localized: "Couldn't load earlier messages", bundle: .module),
                                    message: paginationError
                                ) {
                                    Task { await model.loadEarlier() }
                                }
                            } else {
                                HStack {
                                    Spacer()
                                    Button(String(localized: "Load earlier messages", bundle: .module)) { Task { await model.loadEarlier() } }
                                        .font(.footnote)
                                        .haloBackdropChip()
                                    Spacer()
                                }
                            }
                        }
                        .listRowSeparator(.hidden)
                        .listRowBackground(drawsPage ? Color.clear : nil)
                        // History loads only while this row is on screen (the user is at the top), and continues until the
                        // screen is full or the start marker arrives; opening a room never loads it all.
                        .onAppear { headerVisible = true }
                        .onDisappear { headerVisible = false }
                        .task(id: PaginationTrigger(rows: rows.count, ready: headerVisible && landed && pagingAllowed && !model.navigation.holdsHistory)) {
                            if headerVisible, landed, pagingAllowed, !model.navigation.holdsHistory, paginationError == nil { await model.loadEarlier() }
                        }
                    }
                    // A room with nothing but its setup events (created, joined, settings) says so, above those events
                    // (as a row, so the short-room alignment keeps it clear of them and of the composer).
                    if !canLoadEarlier, !rows.contains(where: \.isConversation) {
                        EmptyState(
                            icon: "bubble.left.and.bubble.right",
                            title: String(localized: "No messages yet", bundle: .module),
                            message: String(localized: "Messages you send here appear in this conversation.", bundle: .module)
                        )
                        // EmptyState wraps ContentUnavailableView which fills what it's offered and can be squeezed; a list row must keep its own
                        // height or the description draws over the setup rows below (founder screenshot, two-line description).
                        .fixedSize(horizontal: false, vertical: true)
                        .haloBackdropChip(cornerRadius: HaloRadius.medium)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("empty-room")
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                    ForEach(model.entries) { entry in listItem(entry) }
                }
                .listStyle(.plain)
                .scrollContentBackground(drawsPage ? .hidden : .automatic)
                .background(backdrop == nil && paper ? HaloColor.bgPrimary : .clear)
                .haloTopFade()
                // A finger dragging the conversation closes the keyboard or panel (the drag gesture below). The list itself
                // never dismisses the keyboard: a programmatic move (a short room's margin changing as the keyboard rises)
                // would count as a scroll, and with interactive dismissal the composer could not follow the finger (it
                // doesn't move with the system keyboard, and iOS sends no keyboard frames during that drag).
                .scrollDismissesKeyboard(.never)
                // A tap on the conversation closes the keyboard or panel; the gesture only exists while one is open.
                .simultaneousGesture(TapGesture().onEnded { input.dismiss() }, including: input.state.mode == .idle && input.state.displayedPanel == nil ? .subviews : .all)
                .opacity(listPlaced || revealedAtOnce || rows.isEmpty || startsPlaced(rows) ? 1 : 0)
                .onChange(of: !rows.isEmpty && (listPlaced || revealedAtOnce || startsPlaced(rows)), initial: true) { _, drawn in
                    if drawn { onRowsDrawn?() }
                }
                .onChange(of: startsPlaced(rows), initial: true) { _, now in if now { revealedAtOnce = true } }
                .onChange(of: listPlaced && !rows.isEmpty, initial: true) { _, visible in if visible { onFirstRows?() } }
                .task {
                    try? await Task.sleep(for: .milliseconds(600))
                    listPlaced = true
                }
                .environment(\.defaultMinListRowHeight, 0)  // rows are as tall as their content, so a group reads as one
                .listSectionSeparator(.hidden)
                .listRowSeparatorTint(.clear)
                .defaultScrollAnchor(.bottom)
                #if canImport(UIKit)
                .background {
                    TimelineScrollViewLocator(handle: scrollHandle)
                        // Also when nothing moves: a chat that has just been placed reports no geometry before its first change.
                        .onChange(of: followsEnd, initial: true) { updateFollowing() }
                }
                // The keyboard, a panel or a taller message field moved the viewport's bottom edge: the content at that edge
                // stays there, in the same layout pass (`ViewportEdgeFollow`, `TimelineScrollViewHandle.viewportChanged`).
                .onScrollGeometryChange(for: TimelineViewport.self) { geometry in
                    TimelineViewport(
                        offsetY: geometry.contentOffset.y, contentHeight: geometry.contentSize.height,
                        containerWidth: geometry.containerSize.width, containerHeight: geometry.containerSize.height,
                        topInset: geometry.contentInsets.top, bottomInset: geometry.contentInsets.bottom)
                } action: { _, _ in
                    updateFollowing()
                    scrollHandle.bottomAligned = !canLoadEarlier
                    scrollHandle.viewportChanged()
                }
                #endif
                // A short room sits just above the composer instead of at the top (`ShortRoomAlignment`).
                .contentMargins(.top, shortRoomTopMargin, for: .scrollContent)
                .onScrollGeometryChange(for: ShortRoomGeometry.self) { geometry in
                    ShortRoomGeometry(
                        containerHeight: geometry.containerSize.height,
                        topInset: geometry.contentInsets.top,
                        bottomInset: geometry.contentInsets.bottom,
                        contentHeight: geometry.contentSize.height,
                        canLoadEarlier: canLoadEarlier
                    )
                } action: { _, value in
                    updateShortRoomMargin(value)
                }
                // "At the bottom" comes from the scroll geometry, not from one row's visibility: that flag could stay true after
                // rows were added above the newest row and then hide that the list had moved away from the bottom.
                // While the list follows the newest row and nothing is scrolling it, any change that leaves it short of the bottom
                // scrolls it back: history arriving above, a row that grows (a reaction), the keyboard, and a lazy list replacing
                // estimated row heights with real ones after the opening scroll (it then drifts up by itself).
                // Any scroll movement — a drag, a fling, a tap on the status bar, an animated jump — stops the following.
                .onScrollGeometryChange(for: BottomGap.self) { geometry in
                    BottomGap(
                        contentHeight: geometry.contentSize.height, bottomInset: geometry.contentInsets.bottom,
                        visibleMaxY: geometry.visibleRect.maxY)
                } action: { _, value in
                    listMeasured(value, proxy: proxy)
                }
                // A finger dragging the conversation puts the keyboard or a panel away. A real drag
                // gesture, not the scroll phase: that also changes for programmatic moves.
                .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { _ in
                    if input.state.mode != .idle || input.state.displayedPanel != nil { input.dismiss() }
                }, including: input.state.mode == .idle && input.state.displayedPanel == nil ? .subviews : .all)
                .onScrollPhaseChange { _, phase in
                    scrollMoving = phase == .interacting || phase == .decelerating || phase == .animating
                    #if canImport(UIKit)
                    updateFollowing()
                    #endif
                    scrollInteracting = phase == .interacting
                    if phase == .interacting {
                        heldPlace = nil
                        jumpToBottomTask?.cancel()
                        jumpToBottomTask = nil
                        prependAnchorTask?.cancel()
                        prependAnchorTask = nil
                        bottomFollow.onUserInteractionStarted(atBottom: bottomVisible)
                        if !landed {
                            landed = true
                            listPlaced = true
                            model.navigation.setAtBottom(bottomVisible)
                        }
                    }
                }
                #if canImport(UIKit)
                .onChange(of: isCovered) { _, covered in
                    if covered, landed, !bottomVisible, let last = model.entries.last?.id {
                        heldPlace = scrollHandle.currentPlace(lastRowID: last)
                    } else if !covered {
                        restoreHeldPlace(release: true)
                    }
                }
                .onAppear { restoreHeldPlace(release: !isCovered) }
                #endif
                // The live chat replaces an excerpt: its end is shown at once, where the landing below then settles. Left to
                // the landing alone, the list showed much older messages for a moment.
                .onChange(of: model.navigation.isFocused) { _, focused in
                    guard !focused, model.navigation.landingRow != nil, let last = rows.last?.id else { return }
                    bottomFollow.pinnedToBottom = true
                    prependAnchorTask?.cancel()
                    #if canImport(UIKit)
                    scrollHandle.keepPicture(for: .milliseconds(300))
                    #endif
                    proxy.scrollTo(model.entryID(ofRow: last), anchor: .bottom)
                }
                .onChange(of: PrependedAnchor.firstStableID(in: rows)) { oldFirst, newFirst in
                    guard model.navigation.landingRow == nil else { return }  // about to be placed at the newest row
                    guard heldPlace == nil else {
                        #if canImport(UIKit)
                        restoreHeldPlace(release: false)
                        #endif
                        return
                    }
                    if let anchor = PrependedAnchor.anchor(
                        oldFirst: oldFirst,
                        newFirst: newFirst,
                        rowIDs: rows.map(\.id),
                        landed: landed,
                        // Nothing follows the end of an excerpt, so there the reader's place is always the one to keep.
                        pinnedToBottom: bottomFollow.pinnedToBottom && !model.navigation.isFocused,
                        interacting: scrollInteracting
                    ) {
                        prependAnchorTask?.cancel()
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) {
                            proxy.scrollTo(model.entryID(ofRow: anchor), anchor: .top)
                        }
                        prependAnchorTask = Task { @MainActor in
                            for delay in [0, 16, 48] {
                                if delay == 0 {
                                    await Task.yield()
                                } else {
                                    try? await Task.sleep(for: .milliseconds(delay))
                                }
                                guard !Task.isCancelled, !scrollInteracting else { return }
                                var followUp = Transaction()
                                followUp.disablesAnimations = true
                                withTransaction(followUp) {
                                    proxy.scrollTo(model.entryID(ofRow: anchor), anchor: .top)
                                }
                            }
                        }
                    }
                }
                .accessibilityIdentifier("timeline")
                // Opening a room: the newest row goes to the bottom. `.defaultScrollAnchor(.bottom)` already opens the list there, so
                // when that row is on screen nothing is scrolled and the list never visibly moves.
                // `.task(id:)` also runs for a value that was already set when this list first appeared (onChange wouldn't).
                .task(id: model.navigation.landingRow) {
                    guard let landing = model.navigation.landingRow else { return }
                    try? await Task.sleep(for: .milliseconds(Self.firstLayoutWait))  // let the list lay the rows out first
                    // A lazy list estimates the height of rows it hasn't laid out, so one jump to a row far below the visible
                    // part lands short; jumping again after each layout converges (at most ~2 s).
                    var confirmed = 0
                    for _ in 0..<16 {
                        if Task.isCancelled { return }
                        // Placed only when the newest row is still there one check later: right after the first scroll the list
                        // replaces estimated row heights with real ones and can move again.
                        if bottomVisible {
                            confirmed += 1
                            if confirmed >= 2 { break }
                            try? await Task.sleep(for: .milliseconds(Self.confirmationGap))
                            continue
                        }
                        confirmed = 0
                        // Landing at the bottom means the newest row now: history can still be arriving in batches after
                        // the landing row was chosen (seen on a reopened room), and that row would leave the list mid-history.
                        #if canImport(UIKit)
                        let moved = scrollHandle.moveToEnd { now in
                            if now != measuredGap.value { listMeasured(now, proxy: proxy) }
                        }
                        if !moved { proxy.scrollTo(model.entryID(ofRow: model.lastRowID ?? landing), anchor: .bottom) }
                        #else
                        proxy.scrollTo(model.entryID(ofRow: model.lastRowID ?? landing), anchor: .bottom)
                        #endif
                        try? await Task.sleep(for: .milliseconds(120))
                    }
                    #if canImport(UIKit)
                    if !model.navigation.isFocused, bottomFollow.pinnedToBottom, !scrollMoving {
                        _ = scrollHandle.moveToEnd { now in
                            if now != measuredGap.value { listMeasured(now, proxy: proxy) }
                        }
                    }
                    #endif
                    listPlaced = true
                    // Settle first: `landingShown()` clears `landingRow`, which changes this task's id and cancels it.
                    try? await Task.sleep(for: .milliseconds(250))  // let the scroll settle before history may load
                    landed = true
                    model.navigation.landingShown()
                    model.navigation.setAtBottom(bottomVisible)
                }
                // A newer last row (own echo or incoming message) scrolls into view when the user is at the bottom. Earlier
                // history prepended at the top doesn't change the last row, so reading old messages isn't disturbed.
                .task(id: rows.last?.id) {
                    // A new last row scrolls into view when already at the bottom or when the user just sent it; when
                    // scrolled up reading history, stay put so the "↓ N new" pill lets the user jump down on their own.
                    guard let last = rows.last, last.id != followedTail else { return }
                    followedTail = last.id
                    guard landed, !model.navigation.isFocused, model.navigation.isAtBottom || last.isOwn else { return }
                    for step in 0..<3 {
                        HaloMotion.animate(HaloMotion.scroll(reduceMotion: reduceMotion)) { proxy.scrollTo(model.entryID(ofRow: last.id), anchor: .bottom) }
                        try? await Task.sleep(for: .milliseconds(step == 0 ? 200 : 250))
                    }
                }
                .onChange(of: model.navigation.jumpRequest) { _, target in
                    guard let target else { return }
                    heldPlace = nil
                    jumpToBottomTask?.cancel()
                    jumpToBottomTask = nil
                    prependAnchorTask?.cancel()
                    prependAnchorTask = nil
                    landed = true
                    listPlaced = true
                    // The newest message, in a list that follows it: it is or comes into view by itself.
                    let isFollowed = target == rows.last?.id && bottomFollow.pinnedToBottom && !model.navigation.isFocused
                    // A reply/pin jump leaves the bottom: new rows must not pull the reader back down.
                    if !isFollowed { bottomFollow.detach() }
                    #if canImport(UIKit)
                    updateFollowing()
                    #endif
                    if target != rows.last?.id {
                        bottomVisible = false
                        model.navigation.setAtBottom(false)
                    }
                    if !isFollowed {
                        HaloMotion.animate(HaloMotion.scroll(reduceMotion: reduceMotion)) { proxy.scrollTo(model.entryID(ofRow: target), anchor: .center) }
                    }
                    model.navigation.jumpHandled()
                    Task {
                        if model.navigation.isFocused {
                            // A list that was just filled estimates its row heights: placed again once they are real.
                            for _ in 0..<3 {
                                try? await Task.sleep(for: .milliseconds(120))
                                proxy.scrollTo(model.entryID(ofRow: target), anchor: .center)
                            }
                        }
                        await confirmBottomAfterJump()
                        try? await Task.sleep(for: .seconds(1.5))
                        model.navigation.clearHighlight()
                    }
                }
                // The marker is above the viewport once the user is at the bottom and the marker is out of sight.
                .overlay(alignment: .top) {
                    if let marker = model.navigation.unreadMarkerID,
                       UnreadPill.isShown(hasMarker: true, landed: landed, markerOnScreen: markerVisible, atBottom: bottomVisible) {
                        Button {
                            jumpToBottomTask?.cancel()
                            jumpToBottomTask = nil
                            bottomFollow.detach()
                            HaloMotion.animate(HaloMotion.scroll(reduceMotion: reduceMotion)) { proxy.scrollTo(model.entryID(ofRow: marker), anchor: .top) }
                        } label: {
                            Label(String(localized: "Jump to unread", bundle: .module), systemImage: "arrow.up")
                                .font(.footnote.bold()).padding(.horizontal, 12).padding(.vertical, 6)
                                // Plain text on an opaque pill, not the tint on material: the pill floats over bubbles of any colour, and
                                // blue on a see-through pill over a lavender bubble failed the audit's contrast check.
                                .foregroundStyle(HaloColor.textPrimary)
                                .background(HaloColor.bgElevated, in: Capsule())
                                .overlay {
                                    if reduceTransparency || colorSchemeContrast == .increased {
                                        Capsule().strokeBorder(HaloColor.textSecondary.opacity(0.45), lineWidth: 1)
                                    }
                                }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .accessibilityIdentifier("jump-to-unread")
                    }
                }
                // When scrolled up, offer a floating button (or "↓ N new" pill) to return to the newest row.
                .overlay(alignment: .bottomTrailing) {
                    ZStack {
                        if landed, model.navigation.offersNewest(bottomVisible: bottomVisible), let last = rows.last?.id {
                            Button {
                                jumpToBottomTask?.cancel()
                                if model.navigation.isFocused {
                                    bottomFollow.beginJumpToBottom()
                                    Task {
                                        await model.navigation.returnToNewest()
                                        bottomFollow.cancelJumpToBottom()
                                    }
                                    return
                                }
                                bottomFollow.beginJumpToBottom()
                                model.navigation.setAtBottom(true)
                                #if canImport(UIKit)
                                scrollHandle.stopScrolling()  // a fling would carry on over the animation
                                #endif
                                jumpToBottomTask = Task { @MainActor in
                                    await JumpToBottom.run(
                                        scroll: {
                                            HaloMotion.animate(HaloMotion.scroll(reduceMotion: reduceMotion)) {
                                                proxy.scrollTo(model.entryID(ofRow: model.lastRowID ?? last), anchor: .bottom)
                                            }
                                        },
                                        position: {
                                            #if canImport(UIKit)
                                            scrollHandle.offsetY
                                            #else
                                            measuredGap.value?.visibleMaxY
                                            #endif
                                        },
                                        isAtBottom: { bottomVisible },
                                        settle: {
                                            #if canImport(UIKit)
                                            let moved = scrollHandle.moveToEnd { now in
                                                if now != measuredGap.value { listMeasured(now, proxy: proxy) }
                                            }
                                            if !moved { proxy.scrollTo(model.entryID(ofRow: model.lastRowID ?? last), anchor: .bottom) }
                                            #else
                                            proxy.scrollTo(model.entryID(ofRow: model.lastRowID ?? last), anchor: .bottom)
                                            #endif
                                        },
                                        pause: { try? await Task.sleep(for: $0) })
                                    // A cancelled jump was replaced or stopped by the reader, who has reset the state already.
                                    if !Task.isCancelled { bottomFollow.cancelJumpToBottom() }
                                }
                            } label: {
                                JumpToNewestLabel(count: model.navigation.isFocused ? 0 : model.navigation.newSinceDetached)
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, HaloSpacing.s)
                            .padding(.bottom, HaloSpacing.m)
                            .accessibilityLabel(model.navigation.isFocused ? String(localized: "Back to the newest messages", bundle: .module) : model.navigation.newSinceDetached > 0 ? String(localized: "\(model.navigation.newSinceDetached) new messages, jump to bottom", bundle: .module) : String(localized: "Jump to bottom", bundle: .module))
                            .accessibilityIdentifier("jump-to-bottom")
                            .transition(HaloMotion.scalePop(reduceMotion: reduceMotion))
                        }
                    }
                    .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: landed && model.navigation.offersNewest(bottomVisible: bottomVisible))
                }
                }
            }
        }
        .haloRoomBackdropEnvironment(backdrop)  // the messages only: sheets below keep their own surfaces
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if horizontalSizeClass == .regular && showsPins {
                    pinnedMessagesBanner(pins: model.pinnedMessages)
                        .frame(maxWidth: HaloLayout.timelineMaxWidth)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, HaloSpacing.l)
                        .padding(.top, HaloSpacing.xs)
                }
                // On iPhone the pill has the middle of the top bar, unless pinned messages are there.
                if horizontalSizeClass == .regular || showsPins {
                    dashboardPill.padding(.top, HaloSpacing.xs)
                }
                if case .active(let share) = model.liveLocationState {
                    LiveLocationActiveBanner(
                        share: share,
                        isStopping: false,
                        now: model.now(),
                        onStop: { Task { await model.stopLiveLocation() } }
                    )
                } else if case .stopping(let share) = model.liveLocationState {
                    LiveLocationActiveBanner(
                        share: share,
                        isStopping: true,
                        now: model.now(),
                        onStop: {}
                    )
                }
            }
        }
        .task(id: landed) { if landed { dashboard?.start() } }
        .onChange(of: scenePhase) { _, phase in
            guard model.isSharingLiveLocation else { return }
            Task { await model.setLiveLocationPaused(phase != .active) }
        }
        .task(id: model.isSharingLiveLocation && scenePhase == .active) {
            guard model.isSharingLiveLocation, scenePhase == .active else { return }
            #if canImport(UIKit)
            let session = CLServiceSession(authorization: .whenInUse)
            defer { session.invalidate() }
            let expiryTask = Task {
                while !Task.isCancelled && model.isSharingLiveLocation {
                    try? await Task.sleep(for: .seconds(15))
                    guard !Task.isCancelled else { return }
                    await model.checkLiveLocationExpiry()
                }
            }
            defer { expiryTask.cancel() }
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    guard !Task.isCancelled, model.isSharingLiveLocation else { break }
                    if let location = update.location {
                        await model.publishLiveLocationUpdate(OutgoingLocation(
                            latitude: location.coordinate.latitude,
                            longitude: location.coordinate.longitude,
                            accuracy: location.horizontalAccuracy,
                            isOwnLocation: true
                        ))
                    }
                }
            } catch { /* best-effort: stream ends on cancellation or permission revocation */ }
            #endif
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                // On iPad and Mac the bar stays empty: the pins and the dashboard pill are under it.
                if horizontalSizeClass != .regular {
                    if showsPins {
                        pinnedMessagesBanner(pins: model.pinnedMessages)
                    } else {
                        dashboardPill
                    }
                }
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            let usesPopoverPanel = ComposerPanelPresentation.style(
                regularWidth: horizontalSizeClass == .regular,
                keyboardOverlap: input.keyboardOverlap,
                isMac: ProcessInfo.processInfo.isiOSAppOnMac
            ) == .popover
            ZStack(alignment: .bottom) {
                if let banner = model.lifecycle.banner, roomSearch?.isPresented != true {
                    RoomLifecycleBanner(
                        state: banner,
                        isWorking: model.lifecycle.isWorking,
                        errorMessage: model.lifecycle.error,
                        onOpenSuccessor: { id in onOpenSuccessor?(id) },
                        onLeaveAndForget: { Task { await model.lifecycle.leaveAndForget() } },
                        onForget: { Task { await model.lifecycle.forget() } },
                        onCancelKnock: { Task { await model.lifecycle.cancelJoinRequest() } }
                    )
                    .frame(maxWidth: horizontalSizeClass == .regular ? HaloLayout.timelineMaxWidth : nil)
                    .frame(maxWidth: .infinity)
                } else if model.selection.isSelecting {
                    // Several messages are being selected: the bar replaces the composer until Cancel or the action is done.
                    SelectionBar(selection: model.selection)
                        .frame(maxWidth: horizontalSizeClass == .regular ? HaloLayout.timelineMaxWidth : nil)
                        .frame(maxWidth: .infinity)
                        .transition(HaloMotion.fade)
                } else {
                    VStack(spacing: 0) {
                        Composer(
                            model: model, input: input, choosingFile: $choosingFile,
                            search: roomSearch, onOpenThreadMessage: openThreadMessageHandler,
                            panelPopoverContent: { panel in
                                #if canImport(UIKit)
                                AnyView(ComposerPanelContent(
                                    panel: panel, model: model, input: input, gifPanel: gifPanel, stickerPanel: stickerPanel,
                                    lifeShare: lifeShare, cardDesigner: cardDesigner, choosingFile: $choosingFile))
                                #else
                                AnyView(EmptyView())
                                #endif
                            })
                            .haloRoomBackdropEnvironment(backdrop)
                            .frame(maxWidth: horizontalSizeClass == .regular ? HaloLayout.timelineMaxWidth : nil)
                            .frame(maxWidth: .infinity)
                        #if canImport(UIKit)
                        if !usesPopoverPanel {
                            ComposerPanelArea(controller: input) { panel in
                                ComposerPanelContent(
                                    panel: panel, model: model, input: input, gifPanel: gifPanel, stickerPanel: stickerPanel,
                                    lifeShare: lifeShare, cardDesigner: cardDesigner, choosingFile: $choosingFile)
                            }
                        }
                        #endif
                    }
                    .transition(HaloMotion.fade)
                }
            }
            .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: model.selection.isSelecting)
        }
        #if canImport(UIKit)
        // The area under the composer holds the keyboard's height itself (`ComposerPanelMetrics.areaHeight`), so the system
        // must not also move the composer for the keyboard: two animations made it dip and creep back in every keyboard/panel
        // swap. Applied always: switching it rebuilds the message field, which then loses focus.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .sheet(item: Binding(get: { model.mediaState.openedFile }, set: { if $0 == nil { model.mediaState.closeFile() } })) {
            QuickLookView(url: $0.url)
                .ignoresSafeArea()
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $viewerPhoto) { photo in
            photoViewer(initial: photo)
        }
        .fullScreenCover(item: Binding(get: { model.mediaState.openedVideo }, set: { if $0 == nil { model.mediaState.closeVideo() } })) { video in
            VideoPlayerSheet(fileURL: video.url, title: video.title, caption: video.caption) {
                model.mediaState.closeVideo()
            }
        }
        #else
        .sheet(item: $viewerPhoto) { photo in
            photoViewer(initial: photo)
        }
        .sheet(item: Binding(get: { model.mediaState.openedVideo }, set: { if $0 == nil { model.mediaState.closeVideo() } })) { video in
            VideoPlayerSheet(fileURL: video.url, title: video.title, caption: video.caption) {
                model.mediaState.closeVideo()
            }
        }
        #endif
        .overlay { EffectsOverlay(model: model.interactive, preferences: model.preferences) }
        .overlay(alignment: .top) {
            if model.navigation.isJumping {
                ProgressView().padding(HaloSpacing.s).haloGlass(.regular, in: .circle).padding(.top, HaloSpacing.s)
                    .accessibilityLabel(String(localized: "Looking for the message", bundle: .module))
            }
        }
        .alert(String(localized: "Message not found", bundle: .module), isPresented: Binding(get: { model.navigation.jumpError != nil }, set: { if !$0 { model.navigation.dismissJumpError() } })) {
            Button(String(localized: "OK", bundle: .module), role: .cancel) {}
        } message: { Text(model.navigation.jumpError ?? "") }
        .alert(String(localized: "Can't open file", bundle: .module), isPresented: Binding(get: { model.mediaState.openFileError != nil }, set: { if !$0 { model.mediaState.dismissOpenFileError() } })) {
            Button(String(localized: "OK", bundle: .module), role: .cancel) {}
        } message: { Text(model.mediaState.openFileError ?? "") }
        .sheet(isPresented: $showingPinnedMessages) {
            PinnedMessagesSheet(model: model)
        }
        .sheet(isPresented: Binding(get: { model.editHistory != nil }, set: { if !$0 { model.closeEditHistory() } })) {
            EditHistoryView(state: model.editHistory ?? .loading)
        }
        .sheet(isPresented: Binding(get: { model.composer.reactionTarget != nil }, set: { if !$0 { model.composer.cancelReactionPicker() } })) {
            ReactionPicker(model: model).presentationDetents([.medium, .large])
        }
        .sheet(item: Binding(get: { model.forwardingRow }, set: { if $0 == nil { model.cancelForward() } })) { row in
            if let forwardVM = model.makeForwardViewModel(for: row) {
                ForwardSheet(model: forwardVM) { model.cancelForward() }
            }
        }
        .modifier(TimelineReminderModifier(model: model.reminders))
        .modifier(ScheduledSendModifier(model: model))
        .sheet(isPresented: Binding(get: { model.selection.forwardModel != nil }, set: { if !$0 { model.selection.endForward() } })) {
            if let forwardVM = model.selection.forwardModel {
                ForwardSheet(model: forwardVM, onDismiss: { model.selection.endForward() }, onCompleted: { model.selection.forwardCompleted() })
            }
        }
        .sheet(item: Binding(get: { model.interactive.activeSheet }, set: { model.interactive.activeSheet = $0 })) { sheet in
            switch sheet {
            case .list(let root):
                ListDetailSheet(root: root, model: model)
                    .presentationDetents([.medium, .large])
            case .ledger(let root):
                LedgerSheet(root: root, model: model)
                    .presentationDetents([.medium, .large])
            case .cardHistory(let root):
                CardHistorySheet(root: root, model: model)
                    .presentationDetents([.medium, .large])
            }
        }
        // A model started ahead of this screen becomes an opened room now; for any other model this does nothing.
        .onAppear {
            model.present()
            model.setActive(scenePhase == .active)
            model.cards.openCollection = onOpenCardCollection
        }
        .task { await model.start() }
        .modifier(TranslationDownloadModifier(model: model.translations))
        .task { await model.lifecycle.refresh() }
        .onChange(of: model.lifecycle.hasClosedRoom) { _, closed in
            if closed { onRoomClosed?() }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            model.setActive(phase == .active)
            if phase == .background { model.interactive.effects.cancelAll() }  // no show, sound or buzz in the background
        }
        .onDisappear {
            model.interactive.effects.cancelAll()
            jumpToBottomTask?.cancel()
            jumpToBottomTask = nil
            prependAnchorTask?.cancel()
            prependAnchorTask = nil
            roomSearch?.close()
            if staysOpen() {
                model.cover()
            } else {
                model.setActive(false)
                Task { await model.stop() }
            }
        }
    }

    #if canImport(UIKit)
    /// Puts the reader back where they were before a page covered the chat. Again after a moment: rows that arrived meanwhile
    /// may reach the list only after it is back on screen. A place is kept through a swipe back that is abandoned.
    private func restoreHeldPlace(release: Bool) {
        guard let place = heldPlace else { return }
        scrollHandle.restore(place, rowIDs: model.entryIDs)
        guard release, scrollHandle.scrollView != nil else { return }  // still off screen: `onAppear` comes next
        prependAnchorTask?.cancel()
        prependAnchorTask = Task {
            for delay in [16, 48, 120] {
                try? await Task.sleep(for: .milliseconds(delay))  // best-effort: cancelled when the reader scrolls
                guard !Task.isCancelled else { return }
                scrollHandle.restore(place, rowIDs: model.entryIDs)
            }
            heldPlace = nil
        }
    }
    #endif

    /// Opens a search match inside a thread; without a thread-message handler the thread opens at its root.
    private var openThreadMessageHandler: (@MainActor (EventID, EventID) -> Void)? {
        if let onOpenThreadMessage { return onOpenThreadMessage }
        if let onOpenThread { return { @MainActor root, _ in onOpenThread(root) } }
        return nil
    }

    private var showsPins: Bool { showsPinnedBanner && !model.pinnedMessages.isEmpty }

    @ViewBuilder private var dashboardPill: some View {
        if let dashboard, let onOpenDashboard, !dashboard.dashboard.highlights.isEmpty {
            RoomDashboardPill(dashboard: dashboard.dashboard, open: onOpenDashboard)
                .transition(HaloMotion.fade)
        }
    }

    private func pinnedMessagesBanner(pins: [TimelineViewModel.PinnedMessage]) -> some View {
        let index = min(max(activePinIndex, 0), pins.count - 1)
        let current = pins[index]
        return Button {
            showingPinnedMessages = true
        } label: {
            HStack(spacing: HaloSpacing.xs) {
                Image(systemName: "pin.fill")
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.accent)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: HaloSpacing.xs) {
                        Text(pins.count == 1 ? String(localized: "Pinned", bundle: .module) : String(localized: "Pinned \(index + 1)/\(pins.count)", bundle: .module))
                            .font(HaloTypography.caption2Emphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                            .lineLimit(1)
                            .haloNumericTextTransition(reduceMotion: reduceMotion)
                        if pins.count > 1 {
                            Spacer(minLength: HaloSpacing.xs)
                            HStack(spacing: 3) {
                                ForEach(0..<min(pins.count, 5), id: \.self) { dot in
                                    Circle()
                                        .fill(dot == index % min(pins.count, 5) ? HaloColor.accent : HaloColor.textSecondary.opacity(0.35))
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .accessibilityHidden(true)
                        }
                    }
                    Text(current.preview)
                        .font(HaloTypography.caption2)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(1)
                        .id(current.eventID)
                        .transition(HaloMotion.fade)
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? .infinity : 230, alignment: .leading)
                .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: index)
            }
            .padding(.horizontal, HaloSpacing.m)
            .padding(.vertical, HaloSpacing.xs)
            .frame(minHeight: 44)
            .contentShape(.capsule)
            .haloGlass(.regular.interactive(), in: .capsule)
            .accessibilityShowsLargeContentViewer()
        }
        .buttonStyle(.plain)
        #if os(iOS)
        .hoverEffect(.highlight)
        #endif
        .highPriorityGesture(
            DragGesture(minimumDistance: 20)
                .onEnded { value in
                    guard pins.count > 1, abs(value.translation.width) > abs(value.translation.height) else { return }
                    HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) {
                        if value.translation.width < -20 {
                            activePinIndex = (index + 1) % pins.count
                        } else if value.translation.width > 20 {
                            activePinIndex = (index - 1 + pins.count) % pins.count
                        }
                    }
                }
        )
        .accessibilityAdjustableAction { direction in
            guard pins.count > 1 else { return }
            HaloMotion.animate(HaloMotion.snappy(reduceMotion: reduceMotion)) {
                switch direction {
                case .increment: activePinIndex = (index + 1) % pins.count
                case .decrement: activePinIndex = (index - 1 + pins.count) % pins.count
                @unknown default: break
                }
            }
        }
        .accessibilityLabel(pins.count == 1 ? String(localized: "Pinned message: \(current.preview)", bundle: .module) : String(localized: "Pinned \(index + 1) of \(pins.count): \(current.preview)", bundle: .module))
        .accessibilityIdentifier("pinned-messages-banner")
    }

    /// One item of the list: a row, or a photo stack.
    @ViewBuilder private func listItem(_ entry: TimelineEntry) -> some View {
        let row = entry.isStack ? model.photoStacks.openRow(in: entry.rows) : entry.rows[0]
        let isHighlighted = entry.rows.contains(where: isRowHighlighted)
        SelectableRow(row: row, selection: model.selection, isStack: entry.isStack) {
            RowView(
                row: row,
                model: model,
                onOpenThread: onOpenThread,
                onOpenPhoto: { rowID in
                    viewerPhoto = model.viewerPhotos.first(where: { $0.id == rowID })
                },
                onSaveAsSticker: onSaveAsSticker,
                stack: entry.isStack ? entry.rows : []
            )
        }
        .frame(maxWidth: horizontalSizeClass == .regular ? HaloLayout.timelineMaxWidth : nil)
        .frame(maxWidth: .infinity)
        .padding(.trailing, InfoCardLayout.messageInset(page: pageWidth, card: trailingCardWidth))
        .background(isHighlighted ? HaloColor.accent.opacity(0.18) : .clear, in: .rect(cornerRadius: 8))
        .animation(HaloMotion.highlightFade(reduceMotion: reduceMotion), value: isHighlighted)
        // The pill's target: whether the first row that was unread at open is on screen.
        .onScrollVisibilityChange { if let marker = model.navigation.unreadMarkerID, entry.contains(rowID: marker) { markerVisible = $0 } }
        .modifier(EntryVisibility(entry: entry, model: model))
        .listRowSeparator(.hidden, edges: .all)
        .listRowBackground(drawsPage ? Color.clear : nil)
        .listRowInsets(insets(for: entry.rows[0]))
    }

    /// Messages of one group sit close together; a new sender turn gets generous air above. Stickers, photos and videos have no
    /// bubble to separate them, so they keep a small gap even inside a group.
    private func insets(for row: TimelineRow) -> EdgeInsets {
        if row.style == .divider || row.style == .marker { return EdgeInsets(top: 10, leading: 16, bottom: 4, trailing: 16) }
        guard row.continuesRun else { return EdgeInsets(top: 13, leading: 16, bottom: 1, trailing: 16) }
        let hasNoBubble = row.isSticker || row.image != nil || row.video != nil
        return EdgeInsets(top: hasNoBubble ? 4 : 2.5, leading: 16, bottom: 0.5, trailing: 16)
    }

    private func isRowHighlighted(_ row: TimelineRow) -> Bool {
        if model.navigation.highlightedRowID == row.id { return true }
        if let roomSearch, roomSearch.isPresented, let target = roomSearch.highlightedEventID, row.eventID == target {
            return true
        }
        return false
    }

    /// A jump says the list leaves its end before it scrolls. When the message is on the last screen nothing moves, so no
    /// measurement follows and "Jump to bottom" stayed over a list that was at its end.
    private func confirmBottomAfterJump() async {
        try? await Task.sleep(for: .milliseconds(350))  // the jump's animation has begun, or has nothing to do
        while scrollMoving, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(50)) }
        guard measuredGap.value?.isAtBottom == true, !bottomVisible || !model.navigation.isAtBottom else { return }
        bottomVisible = true
        model.navigation.setAtBottom(true)
        bottomFollow.pinnedToBottom = true
    }

    #if canImport(UIKit)
    /// Tells the scroll view what it may correct by itself, within a layout pass.
    private func updateFollowing() {
        scrollHandle.followsEdge = landed && !scrollMoving
        scrollHandle.followsEnd = followsEnd
    }

    private var followsEnd: Bool {
        // Also before `landed`: what sync brings while the chat opens must not push the newest row away. A list that isn't at
        // its end yet is left alone (`ContentEndFollow`).
        !scrollMoving && !model.navigation.isFocused && bottomFollow.pinnedToBottom && !bottomFollow.jumpingToBottom
    }
    #endif

    /// Where the end of the list is now, as the scroll geometry or the list itself reports it: updates what depends on being
    /// at the bottom, and moves the list back to its end while it follows the newest row.
    private func listMeasured(_ value: BottomGap, proxy: ScrollViewProxy) {
        measuredGap.value = value
        let atBottom = value.isAtBottom
        if atBottom != bottomVisible {
            bottomVisible = atBottom
        }
        if landed, (!bottomFollow.jumpingToBottom || atBottom), model.navigation.isAtBottom != atBottom {
            model.navigation.setAtBottom(atBottom)
        }
        let fellShort = bottomFollow.onScrollGeometryChanged(atBottom: atBottom, scrollMoving: scrollMoving)
        #if canImport(UIKit)
        updateFollowing()
        #endif
        guard fellShort, !model.navigation.isFocused, let last = model.lastRowID else { return }
        // To the content's end, where the bottom anchor keeps it. The newest row's bottom is 5.7 pt lower (its
        // row insets): aiming there made the two disagree while the keyboard rose, so the list flickered
        // between them and crept 5.7 pt after the keyboard stopped (iPhone 16, 2026-11-30).
        #if canImport(UIKit)
        let moved = scrollHandle.moveToEnd { now in
            if now != measuredGap.value { listMeasured(now, proxy: proxy) }
        }
        if !moved { proxy.scrollTo(model.entryID(ofRow: last), anchor: .bottom) }
        #else
        proxy.scrollTo(model.entryID(ofRow: last), anchor: .bottom)
        #endif
    }

    private func photoViewer(initial: TimelineViewModel.PhotoViewerItem) -> some View {
        let all = model.viewerPhotos
        let photos = all.isEmpty ? [initial] : all
        let byID = Dictionary(uniqueKeysWithValues: photos.map { ($0.id, $0) })
        let items = photos.map {
            PagedMediaItem(id: $0.id, title: $0.sender ?? String(localized: "Photo", bundle: .module), caption: $0.caption, fallbackSymbol: "photo")
        }
        return PagedPhotoViewer(
            items: items,
            initialID: initial.id,
            loadImageFile: { item in
                guard let target = byID[item.id] else { return nil }
                return await model.mediaState.fullImageFile(for: target.image, filename: target.caption ?? "photo.jpg")
            },
            exportItem: { item in
                guard let target = byID[item.id] else { return nil }
                return await model.mediaState.exportViewerPhoto(target)
            },
            onReply: { item in
                guard case .live(let rows, _, _, _) = model.content,
                      let row = rows.first(where: { $0.id == item.id }),
                      row.eventID != nil else { return }
                model.composer.beginReply(row)
            },
            onReact: { item, emoji in
                guard case .live(let rows, _, _, _) = model.content,
                      let row = rows.first(where: { $0.id == item.id }),
                      row.eventID != nil else { return }
                Task { await model.toggleReaction(on: row, key: emoji) }
            },
            onSaveAsSticker: onSaveAsSticker.map { save in
                { data, filename in
                    viewerPhoto = nil
                    save(data, filename)
                }
            }
        )
    }
}

/// A round chevron, with how many messages arrived below as a badge on its top edge.
struct JumpToNewestLabel: View {
    let count: Int

    var body: some View {
        Image(systemName: "chevron.down")
            .font(HaloTypography.title)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)  // larger would outgrow the circle
            .foregroundStyle(HaloColor.textPrimary)
            .frame(width: 44, height: 44)
            .contentShape(.circle)
            .haloGlass(.regular.interactive(), in: .circle)
            .overlay(alignment: .top) {
                if count > 0 {
                    UnreadIndicator(.count(count))
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .fixedSize()
                        .offset(y: -12)  // on the edge, clear of the chevron
                }
            }
    }
}

/// The "Jump to unread" pill shows once the room has landed at the newest message and the first
/// unread message is above the screen.
enum UnreadPill {
    /// The marker row counts as off screen until it reports itself visible.
    static let markerOnScreenAtOpen = false

    static func isShown(hasMarker: Bool, landed: Bool, markerOnScreen: Bool, atBottom: Bool) -> Bool {
        hasMarker && landed && !markerOnScreen && atBottom
    }
}

extension TimelineView {
    /// Applies the short-room margin for `value`, within `ShortRoomAlignment.ChangeBudget`.
    func updateShortRoomMargin(_ value: ShortRoomGeometry) {
        let margin = ShortRoomAlignment.topMargin(
            containerHeight: value.containerHeight,
            topInset: value.topInset,
            bottomInset: value.bottomInset,
            contentHeight: value.contentHeight,
            currentMargin: shortRoomTopMargin,
            canLoadEarlier: value.canLoadEarlier
        )
        guard margin != shortRoomTopMargin else { return }
        guard marginBudget.allows(value, at: Date()) else { return }
        shortRoomTopMargin = margin
    }
}

/// How far the end of the list is below its visible part (≤ 0 at the bottom), and the content height, so a change of either
/// reaches the scroll-geometry action. The visible rect reaches under the composer, so the end is the content plus the bottom
/// inset; measured against the content alone, the newest row could sit half behind the composer and count as at the bottom.
struct BottomGap: Equatable {
    let gap: Double
    let contentHeight: Double

    init(contentHeight: Double, bottomInset: Double, visibleMaxY: Double) {
        gap = contentHeight + bottomInset - visibleMaxY
        self.contentHeight = contentHeight
    }

    init(_ viewport: TimelineViewport) {
        self.init(
            contentHeight: viewport.contentHeight, bottomInset: viewport.bottomInset,
            visibleMaxY: viewport.offsetY + viewport.containerHeight)
    }

    var isAtBottom: Bool { gap <= 8 }
}

@MainActor
private final class MeasuredGap {
    var value: BottomGap?
}

struct PaginationTrigger: Hashable {
    let rows: Int
    let ready: Bool
}

/// A timeline skeleton that appears only when the open wait passes one second (preserves 0-flash on cached rooms).
private struct DelayedLoadingState: View {
    @State private var shown = false

    var body: some View {
        LoadingState(.timeline())
            .opacity(shown ? 1 : 0)
            .task {
                try? await Task.sleep(for: .seconds(1))
                shown = true
            }
    }
}

#endif
