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
        let encrypted = room.countsAsEncrypted
        let canChangeAddresses = levels.canOwnUserSendState(stateEvent: .roomCanonicalAlias)
        let ownServer = try? UserID(own).serverName
        let roomVersion = try? await room.roomInfo().roomVersion  // best-effort: an unknown version offers no requests and hides the label
        return RoomAdminState(
            ownPowerLevel: await MatrixRoomPort.ownPowerLevel(own, in: room, levels), canInvite: levels.canOwnUserInvite(), canRemove: levels.canOwnUserKick(),
            canChangeRoles: levels.canOwnUserSendState(stateEvent: .roomPowerLevels),
            canChangeJoinRule: levels.canOwnUserSendState(stateEvent: .roomJoinRules),
            canChangeHistory: levels.canOwnUserSendState(stateEvent: .roomHistoryVisibility),
            canChangeAddresses: canChangeAddresses,
            canEnableEncryption: !encrypted && levels.canOwnUserSendState(stateEvent: .roomEncryption),
            canChangeDirectoryListing: ownServer != nil && canChangeAddresses,
            supportsJoinRequests: RoomJoinRule.supportsRequests(roomVersion: roomVersion),
            isEncrypted: encrypted, ownServer: ownServer, usersDefault: levels.values().usersDefault,
            roomVersion: roomVersion,
            canUpgradeRoom: levels.canOwnUserSendState(stateEvent: .roomTombstone) && room.successorRoom() == nil,
            canChangeServerACL: levels.canOwnUserSendState(stateEvent: .roomServerAcl))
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

    private func serverState(of room: RoomID) async throws(HaloError) -> ServerRoomState {
        ServerRoomState(api: ClientServerAPI(), access: .init(try await session.signedInClient()), room: room)
    }

    public func setPowerLevel(_ level: Int64, for user: UserID, replacing old: Int64, in id: RoomID) async throws(HaloError) {
        let room = try await session.room(id)
        try await serverState(of: id).setPowerLevel(level, for: user, replacing: old)
        // The server has it. The member list and the user's own permissions come from the SDK's copy, which sync updates a moment
        // later: waiting for that keeps the old role from showing again. Without sync the change still stands.
        for _ in 0..<40 where !Task.isCancelled {
            if let levels = try? await room.getPowerLevels(),  // best-effort: asked again below
               (levels.userPowerLevels()[user.rawValue] ?? levels.values().usersDefault) == level { return }
            try? await Task.sleep(for: .milliseconds(250))
        }
    }

    // Settings are read from the server and not from the SDK's copy: the choice is made against what is shown, and the copy is
    // behind until sync echoes the last change.

    public func joinRule(of id: RoomID) async throws(HaloError) -> RoomJoinRule {
        RoomJoinRule(content: try await serverState(of: id).content("m.room.join_rules"))
    }

    public func setJoinRule(_ rule: RoomJoinRule, in id: RoomID) async throws(HaloError) {
        let new: JoinRule
        switch rule {
        case .inviteOnly: new = .invite
        case .askToJoin: new = .knock
        case .anyone: new = .public
        case .members, .unknown: throw .unsupported("JOIN_RULE")
        }
        let room = try await session.room(id)
        do { try await room.updateJoinRules(newRule: new) } catch { throw ErrorMapper.map(error) }
    }

    public func historyAccess(in id: RoomID) async throws(HaloError) -> RoomHistoryAccess {
        RoomHistoryAccess(content: try await serverState(of: id).content("m.room.history_visibility"))
    }

    public func setHistoryAccess(_ access: RoomHistoryAccess, in id: RoomID) async throws(HaloError) {
        let new: RoomHistoryVisibility
        switch access {
        case .everything: new = .shared
        case .sinceInvited: new = .invited
        case .sinceJoined: new = .joined
        case .anyoneEvenOutside, .unknown: throw .unsupported("HISTORY_VISIBILITY")
        }
        let room = try await session.room(id)
        do { try await room.updateHistoryVisibility(visibility: new) } catch { throw ErrorMapper.map(error) }
    }

    public func addresses(of id: RoomID) async throws(HaloError) -> RoomAddresses { try await serverState(of: id).addresses() }

    public func addAddress(_ alias: RoomAlias, to id: RoomID) async throws(HaloError) { try await serverState(of: id).addAddress(alias) }

    public func removeAddress(_ alias: RoomAlias, from id: RoomID) async throws(HaloError) { try await serverState(of: id).removeAddress(alias) }

    public func setMainAddress(_ alias: RoomAlias, of id: RoomID) async throws(HaloError) { try await serverState(of: id).setMainAddress(alias) }

    public func enableEncryption(in id: RoomID) async throws(HaloError) {
        let room = try await session.room(id)
        guard !room.countsAsEncrypted else { return }
        do { try await room.enableEncryption() } catch { throw ErrorMapper.map(error) }
    }

    public func directoryVisibility(of id: RoomID) async throws(HaloError) -> RoomDirectoryVisibility {
        try await serverState(of: id).directoryVisibility()
    }

    public func setDirectoryVisibility(_ visibility: RoomDirectoryVisibility, in id: RoomID) async throws(HaloError) {
        try await serverState(of: id).setDirectoryVisibility(visibility)
    }

    public func roomVersionCapabilities() async throws(HaloError) -> RoomVersionCapabilities? {
        let client = try await session.signedInClient()
        let placeholder = try RoomID("!capabilities:invalid")
        return try await ServerRoomState(api: ClientServerAPI(), access: .init(client), room: placeholder).roomVersionCapabilities()
    }

    public func upgradeRoom(_ id: RoomID, to newVersion: String) async throws(HaloError) -> RoomID {
        try await serverState(of: id).upgradeRoom(to: newVersion)
    }

    public func powerLevelThresholds(in id: RoomID) async throws(HaloError) -> RoomPowerLevelThresholds {
        try await serverState(of: id).powerLevelThresholds()
    }

    public func setPowerLevelThresholds(_ thresholds: RoomPowerLevelThresholds, replacing old: RoomPowerLevelThresholds, in id: RoomID) async throws(HaloError) {
        let room = try await session.room(id)
        let own = try await session.ownUserID()
        let levels: RoomPowerLevels
        do { levels = try await room.getPowerLevels() } catch { throw ErrorMapper.map(error) }
        let ownLevel = await MatrixRoomPort.ownPowerLevel(own, in: room, levels)
        try RoomPowerLevelsPolicy.validate(updating: thresholds, from: old, ownPowerLevel: ownLevel)
        try await serverState(of: id).setPowerLevelThresholds(thresholds, replacing: old)
    }

    public func serverACL(in id: RoomID) async throws(HaloError) -> RoomServerACL {
        try await serverState(of: id).serverACL()
    }

    public func setServerACL(_ acl: RoomServerACL, in id: RoomID) async throws(HaloError) {
        let own = try await session.ownUserID()
        let ownServer = try? UserID(own).serverName
        try await serverState(of: id).setServerACL(acl, ownServer: ownServer)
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
