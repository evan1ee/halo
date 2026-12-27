import Foundation
import HaloFoundation

/// What the signed-in user may change in a room under its live power levels.
public struct RoomAdminState: Sendable, Equatable {
    public let ownPowerLevel: RoomPowerLevel
    public let canInvite: Bool
    public let canRemove: Bool

    /// Also what counts when power levels can't be read: no control is offered on a guess.
    public static let none = RoomAdminState()

    public init(ownPowerLevel: RoomPowerLevel = .level(0), canInvite: Bool = false, canRemove: Bool = false) {
        self.ownPowerLevel = ownPowerLevel
        self.canInvite = canInvite
        self.canRemove = canRemove
    }
}
