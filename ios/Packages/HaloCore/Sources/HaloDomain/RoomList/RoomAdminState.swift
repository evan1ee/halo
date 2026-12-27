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
    /// Whether people can ask to join a room of this version.
    public let supportsJoinRequests: Bool
    /// Also when that isn't known: nobody is told that new members can read old messages on a guess.
    public let isEncrypted: Bool
    /// The user's own server, the only one they can make addresses on.
    public let ownServer: String?
    /// The level of everybody without one of their own.
    public let usersDefault: Int64

    /// Also what counts when power levels can't be read: no control is offered on a guess.
    public static let none = RoomAdminState()

    public init(
        ownPowerLevel: RoomPowerLevel = .level(0), canInvite: Bool = false, canRemove: Bool = false, canChangeRoles: Bool = false,
        canChangeJoinRule: Bool = false, canChangeHistory: Bool = false, canChangeAddresses: Bool = false,
        supportsJoinRequests: Bool = false, isEncrypted: Bool = true, ownServer: String? = nil, usersDefault: Int64 = 0
    ) {
        self.ownPowerLevel = ownPowerLevel
        self.canInvite = canInvite
        self.canRemove = canRemove
        self.canChangeRoles = canChangeRoles
        self.canChangeJoinRule = canChangeJoinRule
        self.canChangeHistory = canChangeHistory
        self.canChangeAddresses = canChangeAddresses
        self.supportsJoinRequests = supportsJoinRequests
        self.isEncrypted = isEncrypted
        self.ownServer = ownServer
        self.usersDefault = usersDefault
    }

    /// Whether any of the settings every member shares can be changed.
    public var canManageSettings: Bool { canChangeJoinRule || canChangeHistory || canChangeAddresses }
}
