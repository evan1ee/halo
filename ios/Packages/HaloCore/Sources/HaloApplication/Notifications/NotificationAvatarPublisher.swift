import Foundation
import HaloDomain
import HaloFoundation

/// Keeps the notification extension's photos up to date for one account: the people of the direct chats at the top of the
/// list, and whoever's photo a chat on screen shows. Nobody else's photo is copied, and nothing is asked of the server for
/// people the person hasn't seen in Halo.
@MainActor
public final class NotificationAvatarPublisher {
    /// Leaves room in the store for people seen in groups.
    public static let directChatLimit = 50
    /// The size the chat list loads its photos at, so both share one download.
    static let pixels = 96

    private let media: MediaLoader
    /// The account's store; `nil` while signed out or with App Lock on. Read again after every wait: a photo that arrives
    /// after a sign-out must not be written behind the erase.
    private let store: @MainActor () -> (any NotificationAvatarPort)?
    private var loading: Set<MediaRef> = []

    public init(media: MediaLoader, store: @escaping @MainActor () -> (any NotificationAvatarPort)?) {
        self.media = media
        self.store = store
    }

    /// Copies the photos of the people in the newest direct chats.
    public func update(rooms: [RoomSummary]) async {
        let avatars = rooms.lazy.filter { $0.membership == .joined && $0.isDirect }.compactMap(\.avatar).prefix(Self.directChatLimit)
        // One after another: this must not compete with the pictures on screen.
        for avatar in Array(avatars) {
            guard !Task.isCancelled else { return }
            await publish(avatar)
        }
    }

    /// Copies one photo unless it is stored already or being loaded.
    public func publish(_ avatar: MediaRef) async {
        guard let port = store(), !port.has(avatar), loading.insert(avatar).inserted else { return }
        defer { loading.remove(avatar) }
        guard let data = try? await media.thumbnail(avatar, width: Self.pixels, height: Self.pixels),  // best-effort: without a copy the notification shows no photo
              let prepared = await port.prepare(data) else { return }
        store()?.save(prepared, for: avatar)
    }
}
