import Foundation
import HaloFoundation

/// Administration of one room. Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol RoomAdminPort: Sendable {
    /// What the signed-in user may change right now; `.none` when the power levels can't be read.
    func state(of room: RoomID) async -> RoomAdminState

    /// The open requests to join, oldest first: all of them at once, then again after every change, until the reading task ends.
    /// They are approved with `RoomPort.invite` and declined with `RoomPort.removeMember`. Throws when the members can't be read.
    func joinRequests(in room: RoomID) async throws(HaloError) -> AsyncStream<[RoomJoinRequest]>
}
