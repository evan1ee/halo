import Foundation
import HaloFoundation

/// Whether a room appears in the homeserver's public room directory (`/_matrix/client/v3/directory/list/room/{roomId}`).
public enum RoomDirectoryVisibility: String, Sendable, Equatable, Hashable {
    case listed = "public"
    case unlisted = "private"
}

/// Administration of one room. Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol RoomAdminPort: Sendable {
    /// What the signed-in user may change right now; `.none` when the power levels can't be read.
    func state(of room: RoomID) async -> RoomAdminState

    /// The open requests to join, oldest first: all of them at once, then again after every change, until the reading task ends.
    /// They are approved with `RoomPort.invite` and declined with `RoomPort.removeMember`. Throws when the members can't be read.
    func joinRequests(in room: RoomID) async throws(HaloError) -> AsyncStream<[RoomJoinRequest]>

    /// Gives `user` the power level `level`; returns once the server has it. `old` is the level the choice was made against: when it is
    /// another one by now, nothing changes and this throws `.invalidInput("CHANGED_MEANWHILE")`. Throws `.forbidden` when the server refuses.
    func setPowerLevel(_ level: Int64, for user: UserID, replacing old: Int64, in room: RoomID) async throws(HaloError)

    /// Who can join, as the server has it now.
    func joinRule(of room: RoomID) async throws(HaloError) -> RoomJoinRule

    /// Sets one of `RoomJoinRule.offered`; returns once the server has it. Any other rule throws `.unsupported("JOIN_RULE")`.
    func setJoinRule(_ rule: RoomJoinRule, in room: RoomID) async throws(HaloError)

    /// What new members see of earlier messages, as the server has it now.
    func historyAccess(in room: RoomID) async throws(HaloError) -> RoomHistoryAccess

    /// Sets one of `RoomHistoryAccess.offered`; returns once the server has it. Any other throws `.unsupported("HISTORY_VISIBILITY")`.
    func setHistoryAccess(_ access: RoomHistoryAccess, in room: RoomID) async throws(HaloError)

    /// The room's addresses, as the server has them now.
    func addresses(of room: RoomID) async throws(HaloError) -> RoomAddresses

    /// Makes an address on the user's own server and announces it in the room; the first one becomes the main one.
    /// Throws `.invalidInput("ADDRESS_TAKEN")` when it leads to another room.
    func addAddress(_ alias: RoomAlias, to room: RoomID) async throws(HaloError)

    /// Stops announcing the address and, on the user's own server, gives it up.
    func removeAddress(_ alias: RoomAlias, from room: RoomID) async throws(HaloError)

    func setMainAddress(_ alias: RoomAlias, of room: RoomID) async throws(HaloError)

    /// Permanently enables end-to-end encryption (`m.room.encryption`) in an unencrypted room.
    func enableEncryption(in room: RoomID) async throws(HaloError)

    /// Whether the room is published in the user's homeserver public room directory.
    func directoryVisibility(of room: RoomID) async throws(HaloError) -> RoomDirectoryVisibility

    /// Publishes or removes the room from the user's homeserver public room directory.
    func setDirectoryVisibility(_ visibility: RoomDirectoryVisibility, in room: RoomID) async throws(HaloError)
}

extension RoomAdminPort {
    public func enableEncryption(in room: RoomID) async throws(HaloError) { throw .unsupported("ENABLE_ENCRYPTION") }
    public func directoryVisibility(of room: RoomID) async throws(HaloError) -> RoomDirectoryVisibility {
        throw .unsupported("ROOM_DIRECTORY_LISTING")
    }
    public func setDirectoryVisibility(_ visibility: RoomDirectoryVisibility, in room: RoomID) async throws(HaloError) {
        throw .unsupported("ROOM_DIRECTORY_LISTING")
    }
}
