import Foundation
import HaloFoundation

/// What the signed-in user may change in a room under its live power levels.
public struct RoomAdminState: Sendable, Equatable {
    public let ownPowerLevel: RoomPowerLevel
    public let canInvite: Bool
    public let canRemove: Bool
    public let canChangeRoles: Bool
    public let canChangeJoinRule: Bool
    /// Whether people can ask to join a room of this version.
    public let supportsJoinRequests: Bool
    /// The level of everybody without one of their own.
    public let usersDefault: Int64

    /// Also what counts when power levels can't be read: no control is offered on a guess.
    public static let none = RoomAdminState()

    public init(
        ownPowerLevel: RoomPowerLevel = .level(0), canInvite: Bool = false, canRemove: Bool = false, canChangeRoles: Bool = false,
        canChangeJoinRule: Bool = false, supportsJoinRequests: Bool = false, usersDefault: Int64 = 0
    ) {
        self.ownPowerLevel = ownPowerLevel
        self.canInvite = canInvite
        self.canRemove = canRemove
        self.canChangeRoles = canChangeRoles
        self.canChangeJoinRule = canChangeJoinRule
        self.supportsJoinRequests = supportsJoinRequests
        self.usersDefault = usersDefault
    }

    /// Whether any of the settings every member shares can be changed.
    public var canManageSettings: Bool { canChangeJoinRule }
}
