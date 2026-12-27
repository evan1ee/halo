import Foundation
import HaloFoundation

/// What the signed-in user may change in a room under its live power levels.
public struct RoomAdminState: Sendable, Equatable {
    public let ownPowerLevel: RoomPowerLevel
    public let canInvite: Bool
    public let canRemove: Bool
    public let canChangeRoles: Bool
    /// The level of everybody without one of their own.
    public let usersDefault: Int64

    /// Also what counts when power levels can't be read: no control is offered on a guess.
    public static let none = RoomAdminState()

    public init(
        ownPowerLevel: RoomPowerLevel = .level(0), canInvite: Bool = false, canRemove: Bool = false, canChangeRoles: Bool = false, usersDefault: Int64 = 0
    ) {
        self.ownPowerLevel = ownPowerLevel
        self.canInvite = canInvite
        self.canRemove = canRemove
        self.canChangeRoles = canChangeRoles
        self.usersDefault = usersDefault
    }
}
