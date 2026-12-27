import Foundation
import HaloFoundation

/// Room details and management. Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol RoomPort: Sendable {
    /// Name, topic, encryption, member count and the user's notification mode. Throws `.notFound` for an unknown room.
    func details(_ room: RoomID) async throws(HaloError) -> RoomDetails

    /// Joined and invited members, administrators first, then by name. Loads the first `limit` only.
    func members(_ room: RoomID, limit: Int) async throws(HaloError) -> [RoomMemberInfo]

    /// Banned members of `room`, alphabetically by title. Loads the first `limit` only.
    func bannedMembers(_ room: RoomID, limit: Int) async throws(HaloError) -> [RoomMemberInfo]

    /// Removes (kicks) a joined member or withdraws an invitation. Throws `.forbidden` when power levels refuse.
    func removeMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError)

    /// Bans a user from `room`. Throws `.forbidden` when power levels refuse.
    func banMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError)

    /// Unbans a previously banned user in `room`. Throws `.forbidden` when power levels refuse.
    func unbanMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError)

    /// Stores the user's own mode for the room as a push rule, so every device follows it.
    func setNotificationMode(_ mode: RoomNotificationChoice, in room: RoomID) async throws(HaloError)

    /// Sets the room name and topic; an empty string clears the topic. Throws `.forbidden` without the power level.
    func setDetails(name: String, topic: String, in room: RoomID) async throws(HaloError)

    /// Uploads `data` (an image already shrunk) as the room's avatar. Throws `.forbidden` without the power level.
    func setAvatar(mimeType: String, data: Data, in room: RoomID) async throws(HaloError)

    func removeAvatar(in room: RoomID) async throws(HaloError)

    /// Invites `users` to the room. Throws `.forbidden` without the power level.
    func invite(_ users: [UserID], to room: RoomID) async throws(HaloError)

    /// Accepts an invitation: joins the room. Throws `.notFound` when the invitation was withdrawn.
    func acceptInvite(_ room: RoomID) async throws(HaloError)

    /// The room's name, topic and size, to show with an invitation. Throws `.notFound` when the room can't be previewed.
    func invitePreview(_ room: RoomID) async throws(HaloError) -> RoomInvitePreview

    /// Declines an invitation: leaves the invited room.
    func declineInvite(_ room: RoomID) async throws(HaloError)

    /// Adds or removes the room from the favourites (`m.favourite` tag).
    func setFavourite(_ favourite: Bool, in room: RoomID) async throws(HaloError)

    /// Adds or removes the room from the low-priority chats (`m.lowpriority` tag, shared with Element).
    /// A room is never a favourite and low priority at once: setting one clears the other (the SDK's tag rule).
    func setLowPriority(_ lowPriority: Bool, in room: RoomID) async throws(HaloError)

    func leave(_ room: RoomID) async throws(HaloError)

    /// Reports one message to the admin of the user's own homeserver (`POST /report`). Halo runs no report inbox
    /// and never sees the report. `reason` is optional per the Matrix spec.
    func reportMessage(_ event: EventID, in room: RoomID, reason: String?) async throws(HaloError)

    /// Reports a whole room to the admin of the user's own homeserver. A room report needs a `reason`.
    func reportRoom(_ room: RoomID, reason: String) async throws(HaloError)

    /// Forgets a left or banned room on the homeserver so it never lingers as a stuck row.
    func forget(_ room: RoomID) async throws(HaloError)

    /// Previews a room by room ID (`!…`) or alias (`#…`), reporting membership and join rule (knock, invite-only, banned, public).
    func previewRoom(address: String) async throws(HaloError) -> RoomLifecyclePreview

    /// Sends a knock request to join a knock-enabled room (`address` is a room ID or alias).
    func knock(address: String, reason: String?) async throws(HaloError) -> RoomID

    /// Known rooms whose membership is `.knocked`, `.left`, or `.banned` (non-spaces), so the user can cancel, rejoin, or forget them.
    func inactiveRooms() async -> [RoomSummary]

    /// Recent media items (photos, videos, audio, files) in `room`, newest first.
    func mediaGallery(in room: RoomID, limit: Int) async throws(HaloError) -> [RoomMediaItem]

    /// Opens a paged media gallery session for `room` so scrolling loads older pages without re-fetching from the start.
    func openMediaGallery(in room: RoomID) async throws(HaloError) -> any RoomMediaGallerySession

    /// The polls of `room` and their votes, kept up to date until closed.
    func openPolls(in room: RoomID) async throws(HaloError) -> any RoomPollSession

    /// The threads of `room`, a page at a time.
    func openThreads(in room: RoomID) async throws(HaloError) -> any RoomThreadSession

    /// Recent messages in `room` in chronological order (oldest first) for on-demand encrypted export.
    func exportMessages(in room: RoomID, limit: Int) async throws(HaloError) -> [RoomExportMessage]

    /// Reads the signed-in user's own `m.room.member` display name and avatar in `room`.
    func ownRoomProfile(in room: RoomID) async throws(HaloError) -> RoomOwnProfile

    /// Sets or clears (`nil`) the signed-in user's per-room display name, preserving `membership: "join"`.
    func setOwnRoomDisplayName(_ displayName: String?, in room: RoomID) async throws(HaloError)

    /// Uploads `data` and sets it as the signed-in user's per-room avatar, preserving `membership: "join"`.
    func setOwnRoomAvatar(mimeType: String, data: Data, in room: RoomID) async throws(HaloError)

    /// Removes the signed-in user's per-room avatar, preserving `membership: "join"`.
    func removeOwnRoomAvatar(in room: RoomID) async throws(HaloError)

    /// Resets the signed-in user's per-room display name and avatar back to their global account profile.
    func resetOwnRoomProfile(in room: RoomID) async throws(HaloError)
}

/// A live, paged reader for one room's media gallery.
public protocol RoomMediaGallerySession: Sendable {
    /// Returns the next page of up to `limit` media items (newest first within the page, older than previous pages).
    func nextPage(limit: Int) async throws(HaloError) -> MediaGalleryPage
    /// Releases the underlying timeline and subscriptions.
    func close() async
}

private actor SinglePageMediaGallerySession: RoomMediaGallerySession {
    private let port: any RoomPort
    private let room: RoomID
    private var loaded = false

    init(port: any RoomPort, room: RoomID) {
        self.port = port
        self.room = room
    }

    func nextPage(limit: Int) async throws(HaloError) -> MediaGalleryPage {
        guard !loaded else { return MediaGalleryPage(items: [], hasMore: false) }
        loaded = true
        let items = try await port.mediaGallery(in: room, limit: limit)
        return MediaGalleryPage(items: items, hasMore: false)
    }

    func close() async {}
}

extension RoomPort {
    public func bannedMembers(_ room: RoomID, limit: Int) async throws(HaloError) -> [RoomMemberInfo] { [] }
    public func removeMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError) {
        throw .unsupported("KICK")
    }
    public func banMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError) {
        throw .unsupported("BAN")
    }
    public func unbanMember(_ user: UserID, from room: RoomID, reason: String?) async throws(HaloError) {
        throw .unsupported("UNBAN")
    }
    public func reportMessage(_ event: EventID, in room: RoomID, reason: String?) async throws(HaloError) {
        throw .unsupported("REPORT")
    }
    public func reportRoom(_ room: RoomID, reason: String) async throws(HaloError) {
        throw .unsupported("REPORT")
    }
    public func forget(_ room: RoomID) async throws(HaloError) {}
    public func previewRoom(address: String) async throws(HaloError) -> RoomLifecyclePreview {
        RoomLifecyclePreview(roomID: try? RoomID(address), address: address, joinAccess: .unknown)
    }
    public func knock(address: String, reason: String?) async throws(HaloError) -> RoomID {
        throw .unsupported("KNOCK")
    }
    public func inactiveRooms() async -> [RoomSummary] { [] }
    public func mediaGallery(in room: RoomID, limit: Int) async throws(HaloError) -> [RoomMediaItem] { [] }
    public func openMediaGallery(in room: RoomID) async throws(HaloError) -> any RoomMediaGallerySession {
        SinglePageMediaGallerySession(port: self, room: room)
    }
    public func openPolls(in room: RoomID) async throws(HaloError) -> any RoomPollSession { throw .unsupported("POLLS") }
    public func openThreads(in room: RoomID) async throws(HaloError) -> any RoomThreadSession { throw .unsupported("THREADS") }
    public func exportMessages(in room: RoomID, limit: Int) async throws(HaloError) -> [RoomExportMessage] { [] }
    public func ownRoomProfile(in room: RoomID) async throws(HaloError) -> RoomOwnProfile {
        throw .unsupported("ROOM_PROFILE")
    }
    public func setOwnRoomDisplayName(_ displayName: String?, in room: RoomID) async throws(HaloError) {
        throw .unsupported("ROOM_PROFILE")
    }
    public func setOwnRoomAvatar(mimeType: String, data: Data, in room: RoomID) async throws(HaloError) {
        throw .unsupported("ROOM_PROFILE")
    }
    public func removeOwnRoomAvatar(in room: RoomID) async throws(HaloError) {
        throw .unsupported("ROOM_PROFILE")
    }
    public func resetOwnRoomProfile(in room: RoomID) async throws(HaloError) {
        throw .unsupported("ROOM_PROFILE")
    }
}
