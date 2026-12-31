import HaloApplication
import SwiftUI

/// Copies the photos of the people in direct chats for the notification extension, as the chat list changes (ADR-0048).
struct NotificationAvatarModifier: ViewModifier {
    let root: AppRoot

    private struct Inputs: Equatable {
        let isSignedIn: Bool
        let appLockEnabled: Bool
    }

    private var inputs: Inputs {
        var isSignedIn = false
        if case .signedIn = root.auth.screen { isSignedIn = true }
        return Inputs(isSignedIn: isSignedIn, appLockEnabled: root.appLock.isEnabled)
    }

    func body(content: Content) -> some View {
        content.task(id: inputs) {
            // The summaries, not the rows on screen: a row shows the room's own picture when it has one, not the person's photo.
            // The first one comes at once, also when signed out or locked: the publisher then forgets what it had copied.
            for await rooms in await root.roomCoordinator.summaryChanges() {
                await root.notificationAvatars.update(rooms: rooms)
            }
        }
    }
}
