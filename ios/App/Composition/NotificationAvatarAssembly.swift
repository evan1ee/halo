import FeatureRoomList
import HaloApplication
import SwiftUI

/// Copies the photos of the people in direct chats for the notification extension, as the chat list changes (ADR-0048).
struct NotificationAvatarModifier: ViewModifier {
    let root: AppRoot

    private struct Inputs: Equatable {
        let content: RoomListViewModel.Content
        let isSignedIn: Bool
        let appLockEnabled: Bool
    }

    private var inputs: Inputs {
        var isSignedIn = false
        if case .signedIn = root.auth.screen { isSignedIn = true }
        return Inputs(content: root.roomList.content, isSignedIn: isSignedIn, appLockEnabled: root.appLock.isEnabled)
    }

    func body(content: Content) -> some View {
        content.task(id: inputs) {
            guard inputs.isSignedIn, !inputs.appLockEnabled else { return }
            await root.notificationAvatars.update(rooms: await root.roomCoordinator.rooms)
        }
    }
}
