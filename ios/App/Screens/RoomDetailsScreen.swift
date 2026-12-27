import FeatureProfile
import FeatureRoomDetails
import HaloApplication
import HaloFoundation
import SwiftUI

/// Pushed Room info page on the single `NavigationStack`.
struct RoomDetailsScreen: View {
    @State private var model: RoomDetailsViewModel
    private let root: AppRoot
    private let room: RoomID
    private let openRoom: @MainActor (RoomID) -> Void
    private let onSearchInRoom: @MainActor () -> Void
    private let onOpenBadges: @MainActor () -> Void
    private let onOpenThreads: @MainActor () -> Void
    private let onShowInChat: @MainActor (EventID) -> Void
    private let onLeft: @MainActor () -> Void
    @State private var dashboard: RoomDashboardModel?
    private let tab: RoomDetailsTab

    init(
        root: AppRoot,
        room: RoomID,
        tab: RoomDetailsTab = .info,
        openRoom: @escaping @MainActor (RoomID) -> Void,
        onSearchInRoom: @escaping @MainActor () -> Void = {},
        onOpenBadges: @escaping @MainActor () -> Void = {},
        onOpenThreads: @escaping @MainActor () -> Void,
        onShowInChat: @escaping @MainActor (EventID) -> Void,
        onLeft: @escaping @MainActor () -> Void
    ) {
        self.onOpenBadges = onOpenBadges
        self.onOpenThreads = onOpenThreads
        self.root = root
        self.room = room
        self.openRoom = openRoom
        self.onSearchInRoom = onSearchInRoom
        self.onShowInChat = onShowInChat
        self.onLeft = onLeft
        self.tab = tab
        _dashboard = State(initialValue: root.roomDashboard(for: room))
        _model = State(initialValue: root.makeRoomDetails(room: room))
    }

    var body: some View {
        RoomDetailsView(
            model: model,
            dashboard: dashboard,
            tab: tab,
            profileSheet: { member, dismissProfile in
                root.makeUserProfile(member: member, in: room, onOpenRoom: { target in
                    dismissProfile()
                    openRoom(target)
                }).map { AnyView(UserProfileView(model: $0)) }
            },
            onOpenSuccessor: { successor in openRoom(successor) },
            onSearchInRoom: onSearchInRoom,
            onOpenBadges: onOpenBadges,
            onOpenThreads: onOpenThreads,
            onShowInChat: onShowInChat,
            onLeft: onLeft
        )
    }
}
