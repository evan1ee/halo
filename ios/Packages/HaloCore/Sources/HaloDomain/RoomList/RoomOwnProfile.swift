import HaloFoundation

/// The signed-in user's own `m.room.member` profile inside a specific room.
public struct RoomOwnProfile: Sendable, Equatable {
    public let displayName: String?
    public let avatar: MediaRef?

    public init(displayName: String? = nil, avatar: MediaRef? = nil) {
        self.displayName = displayName
        self.avatar = avatar
    }
}
