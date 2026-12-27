import Foundation
import HaloFoundation

/// What the signed-in user may change in a room under its live power levels.
public struct RoomAdminState: Sendable, Equatable {
    public let ownPowerLevel: RoomPowerLevel
    public let canInvite: Bool
    public let canRemove: Bool
    public let canChangeRoles: Bool
    public let canChangeJoinRule: Bool
    public let canChangeHistory: Bool
    public let canChangeAddresses: Bool
    /// Whether the room is currently unencrypted and the user may send `m.room.encryption`.
    public let canEnableEncryption: Bool
    /// Whether the user may publish or hide this room in the homeserver's public room directory.
    public let canChangeDirectoryListing: Bool
    /// Whether people can ask to join a room of this version.
    public let supportsJoinRequests: Bool
    /// Also when that isn't known: nobody is told that new members can read old messages on a guess.
    public let isEncrypted: Bool
    /// The user's own server, the only one they can make addresses on.
    public let ownServer: String?
    /// The level of everybody without one of their own.
    public let usersDefault: Int64
    /// Matrix room version (e.g. `"10"`, `"11"`, `"12"`), when known.
    public let roomVersion: String?
    /// Whether the user may send `m.room.tombstone` and the room has not already been replaced.
    public let canUpgradeRoom: Bool
    /// Whether the user may send `m.room.server_acl`.
    public let canChangeServerACL: Bool

    /// Also what counts when power levels can't be read: no control is offered on a guess.
    public static let none = RoomAdminState()

    public init(
        ownPowerLevel: RoomPowerLevel = .level(0), canInvite: Bool = false, canRemove: Bool = false, canChangeRoles: Bool = false,
        canChangeJoinRule: Bool = false, canChangeHistory: Bool = false, canChangeAddresses: Bool = false,
        canEnableEncryption: Bool = false, canChangeDirectoryListing: Bool = false,
        supportsJoinRequests: Bool = false, isEncrypted: Bool = true, ownServer: String? = nil, usersDefault: Int64 = 0,
        roomVersion: String? = nil, canUpgradeRoom: Bool = false, canChangeServerACL: Bool = false
    ) {
        self.ownPowerLevel = ownPowerLevel
        self.canInvite = canInvite
        self.canRemove = canRemove
        self.canChangeRoles = canChangeRoles
        self.canChangeJoinRule = canChangeJoinRule
        self.canChangeHistory = canChangeHistory
        self.canChangeAddresses = canChangeAddresses
        self.canEnableEncryption = canEnableEncryption
        self.canChangeDirectoryListing = canChangeDirectoryListing
        self.supportsJoinRequests = supportsJoinRequests
        self.isEncrypted = isEncrypted
        self.ownServer = ownServer
        self.usersDefault = usersDefault
        self.roomVersion = roomVersion
        self.canUpgradeRoom = canUpgradeRoom
        self.canChangeServerACL = canChangeServerACL
    }

    /// Whether any of the settings every member shares can be changed.
    public var canManageSettings: Bool {
        canChangeJoinRule || canChangeHistory || canChangeAddresses || canEnableEncryption || canChangeDirectoryListing
            || canChangeRoles || canChangeServerACL || canUpgradeRoom
    }
}
