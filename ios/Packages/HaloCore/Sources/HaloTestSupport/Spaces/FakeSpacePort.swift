import HaloDomain
import HaloFoundation
import Synchronization

/// Configurable in-memory `SpacePort` for unit tests.
public final class FakeSpacePort: SpacePort {
    private struct State {
        var spaces: [SpaceSummary] = []
        var hierarchies: [RoomID: [SpaceHierarchyPage]] = [:]
        var nextError: HaloError?
        var acceptedInvites: [RoomID] = []
        var declinedInvites: [RoomID] = []
        var leftSpaces: [RoomID] = []
    }

    private let state = Mutex(State())

    public init() {}

    public func setSpaces(_ spaces: [SpaceSummary]) {
        state.withLock { $0.spaces = spaces }
    }

    public func setHierarchy(_ page: SpaceHierarchyPage, for spaceID: RoomID) {
        state.withLock { $0.hierarchies[spaceID] = [page] }
    }

    public func setHierarchyPages(_ pages: [SpaceHierarchyPage], for spaceID: RoomID) {
        state.withLock { $0.hierarchies[spaceID] = pages }
    }

    public func failNext(with error: HaloError?) {
        state.withLock { $0.nextError = error }
    }

    public var acceptedInvites: [RoomID] { state.withLock { $0.acceptedInvites } }
    public var declinedInvites: [RoomID] { state.withLock { $0.declinedInvites } }
    public var leftSpaces: [RoomID] { state.withLock { $0.leftSpaces } }

    private func takeError() throws(HaloError) {
        let error = state.withLock { state -> HaloError? in
            let next = state.nextError
            state.nextError = nil
            return next
        }
        if let error { throw error }
    }

    public func spaces() async throws(HaloError) -> [SpaceSummary] {
        try takeError()
        return state.withLock { $0.spaces }
    }

    public func hierarchy(
        spaceID: RoomID,
        from nextBatch: String?,
        limit: Int,
        suggestedOnly: Bool
    ) async throws(HaloError) -> SpaceHierarchyPage {
        try takeError()
        let pages = state.withLock { $0.hierarchies[spaceID] ?? [] }
        guard !pages.isEmpty else {
            return SpaceHierarchyPage(spaceID: spaceID, items: [], nextBatch: nil)
        }
        if let nextBatch,
           let idx = pages.firstIndex(where: { $0.nextBatch == nextBatch }),
           idx + 1 < pages.count {
            return pages[idx + 1]
        }
        if nextBatch == nil {
            return pages[0]
        }
        return SpaceHierarchyPage(spaceID: spaceID, items: [], nextBatch: nil)
    }

    public func acceptInvite(to spaceID: RoomID) async throws(HaloError) {
        try takeError()
        state.withLock { state in
            state.acceptedInvites.append(spaceID)
            if let idx = state.spaces.firstIndex(where: { $0.id == spaceID }) {
                let s = state.spaces[idx]
                state.spaces[idx] = SpaceSummary(
                    id: s.id, name: s.name, topic: s.topic, avatar: s.avatar, canonicalAlias: s.canonicalAlias,
                    membership: .joined, memberCount: s.memberCount, childRoomIDs: s.childRoomIDs,
                    subSpaceIDs: s.subSpaceIDs, isTopLevel: s.isTopLevel, canManageChildren: s.canManageChildren, inviter: nil
                )
            }
        }
    }

    public func declineInvite(to spaceID: RoomID) async throws(HaloError) {
        try takeError()
        state.withLock { state in
            state.declinedInvites.append(spaceID)
            state.spaces.removeAll { $0.id == spaceID }
        }
    }

    public func leaveSpace(_ spaceID: RoomID) async throws(HaloError) {
        try takeError()
        state.withLock { state in
            state.leftSpaces.append(spaceID)
            state.spaces.removeAll { $0.id == spaceID }
        }
    }
}
