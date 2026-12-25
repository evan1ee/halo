import FeatureProfile
import FeatureRoomDetails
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
        self.room = room
        self.openRoom = openRoom
        self.onSearchInRoom = onSearchInRoom
        self.onLeft = onLeft
        _model = State(initialValue: root.makeRoomDetails(room: room))
    }

    var body: some View {
        RoomDetailsView(
            model: model,
            profileSheet: { member, dismissProfile in
                root.makeUserProfile(member: member, in: room, onOpenRoom: { target in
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
