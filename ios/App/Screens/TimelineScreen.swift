import FeatureRoomList
import FeatureStickers
import FeatureTimeline
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Keeps the view model alive for the lifetime of the pushed room screen.
struct TimelineScreen: View {
    @State private var model: TimelineViewModel
    @State private var roomSearch: RoomSearchViewModel
    @State private var stickers: StickerPanelViewModel
    @State private var klipyGIFs: KlipyPanelModel?
    @State private var klipyStickers: KlipyPanelModel?
    /// The Share tab's LifeShare for this chat, one model for the room's life on screen.
    @State private var lifeSharePanel: LifeSharePanel?
    @State private var stickerToSave: PendingStickerSave?
    @State private var title = ""
    /// The room has finished arriving (no navigation transition in flight over it).
    @State private var isOnScreen = false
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
            backdrop: root.roomBackgrounds.backdrop(for: room),
            roomTitle: title.isEmpty ? nil : title,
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
            ToolbarItem(placement: .topBarTrailing) {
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
                .haloGlass(.regular.interactive(), in: .circle)
            }
            .sharedBackgroundVisibility(.hidden)
        }
        .onChange(of: pendingRoomSearch, initial: true) { _, target in
            guard target == room else { return }
            pendingRoomSearch = nil
            roomSearch.open(holdingFocus: !isOnScreen)
        }
        .background {
            ScreenAppearance { onScreen in
                isOnScreen = onScreen
                if onScreen { roomSearch.releaseFocus() }
            }
        }
        .onChange(of: inspectorRoom) { _, new in
            // A rename made in the inspector shows in the title when it closes.
            if new == nil { Task { title = await root.roomName(room) ?? title } }
        }
        .task { title = await root.roomName(room) ?? String(localized: "Unnamed chat") }
        .onAppear { Task { title = await root.roomName(room) ?? title } }
    }
}
