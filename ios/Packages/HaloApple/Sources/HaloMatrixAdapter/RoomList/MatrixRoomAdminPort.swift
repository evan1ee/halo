import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `RoomAdminPort` over the SDK's `Room`.
public final class MatrixRoomAdminPort: RoomAdminPort {
    private let session: MatrixSessionPort

    public init(session: MatrixSessionPort) { self.session = session }

    public func state(of id: RoomID) async -> RoomAdminState {
        guard let room = try? await session.room(id), room.membership() == .joined, let own = try? await session.ownUserID(),  // best-effort: fail-closed; no controls without power levels
              let levels = try? await room.getPowerLevels() else { return .none }  // best-effort: as above
        return RoomAdminState(
            ownPowerLevel: await MatrixRoomPort.ownPowerLevel(own, in: room, levels), canInvite: levels.canOwnUserInvite(), canRemove: levels.canOwnUserKick())
    }

    public func joinRequests(in id: RoomID) async throws(HaloError) -> AsyncStream<[RoomJoinRequest]> {
        let room = try await session.room(id)
        do {
            // The subscription only logs a member list it can't load and then says nothing. Loading it here first makes that an
            // error to show; the subscription then answers from the store.
            _ = try await room.members()
            let (stream, continuation) = AsyncStream.makeStream(of: [RoomJoinRequest].self, bufferingPolicy: .bufferingNewest(1))
            let handle = try await room.subscribeToKnockRequests(listener: JoinRequestListener(continuation))
            continuation.onTermination = { _ in handle.cancel() }
            return stream
        } catch { throw ErrorMapper.map(error) }
    }

    static func joinRequest(_ request: KnockRequest) -> RoomJoinRequest? {
        guard let id = try? EventID(request.eventId), let user = try? UserID(request.userId) else { return nil }
        return RoomJoinRequest(
            id: id, user: user, displayName: request.displayName, avatar: MatrixRoomListPort.avatar(request.avatarUrl), reason: request.reason,
            date: request.timestamp.map(TimelineMapper.date))
    }
}

private final class JoinRequestListener: KnockRequestsListener {
    private let continuation: AsyncStream<[RoomJoinRequest]>.Continuation
    init(_ continuation: AsyncStream<[RoomJoinRequest]>.Continuation) { self.continuation = continuation }

    func call(joinRequests: [KnockRequest]) {
        continuation.yield(joinRequests.compactMap(MatrixRoomAdminPort.joinRequest)
            .sorted { ($0.date ?? .distantPast, $0.user.rawValue) < ($1.date ?? .distantPast, $1.user.rawValue) })
    }
}
