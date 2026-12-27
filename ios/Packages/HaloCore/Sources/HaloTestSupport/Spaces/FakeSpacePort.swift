import Foundation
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
        var createdSpaces: [(id: RoomID, name: String, topic: String?, isPublic: Bool, invite: [UserID])] = []
        var updatedDetails: [(spaceID: RoomID, name: String?, topic: String?)] = []
        var updatedAvatars: [(spaceID: RoomID, mimeType: String, size: Int)] = []
        var invitedUsers: [(userID: UserID, spaceID: RoomID)] = []
        var addedChildren: [(childID: RoomID, spaceID: RoomID, suggested: Bool)] = []
        var suggestedUpdates: [(childID: RoomID, spaceID: RoomID, suggested: Bool, via: [String], order: String?)] = []
        var removedChildren: [(childID: RoomID, spaceID: RoomID)] = []
        var createdCounter = 0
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
    public var createdSpaces: [(id: RoomID, name: String, topic: String?, isPublic: Bool, invite: [UserID])] { state.withLock { $0.createdSpaces } }
    public var updatedDetails: [(spaceID: RoomID, name: String?, topic: String?)] { state.withLock { $0.updatedDetails } }
    public var updatedAvatars: [(spaceID: RoomID, mimeType: String, size: Int)] { state.withLock { $0.updatedAvatars } }
    public var invitedUsers: [(userID: UserID, spaceID: RoomID)] { state.withLock { $0.invitedUsers } }
    public var addedChildren: [(childID: RoomID, spaceID: RoomID, suggested: Bool)] { state.withLock { $0.addedChildren } }
    public var suggestedUpdates: [(childID: RoomID, spaceID: RoomID, suggested: Bool, via: [String], order: String?)] { state.withLock { $0.suggestedUpdates } }
    public var removedChildren: [(childID: RoomID, spaceID: RoomID)] { state.withLock { $0.removedChildren } }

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

    public func createSpace(name: String, topic: String?, isPublic: Bool, invite: [UserID]) async throws(HaloError) -> RoomID {
        try takeError()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .invalidInput("SPACE_NAME") }
        let counter = state.withLock { state -> Int in
            state.createdCounter += 1
            return state.createdCounter
        }
        let id = try RoomID("!space-\(counter):example.org")
        state.withLock { state in
            state.createdSpaces.append((id: id, name: trimmed, topic: topic, isPublic: isPublic, invite: invite))
            state.spaces.append(SpaceSummary(
                id: id, name: trimmed, topic: topic, membership: .joined, isTopLevel: true,
                canManageChildren: true,
                capabilities: SpaceCapabilities(canEditName: true, canEditTopic: true, canEditAvatar: true, canInvite: true, canManageChildren: true)
            ))
        }
        return id
    }

    public func updateSpace(_ spaceID: RoomID, name: String?, topic: String?) async throws(HaloError) {
        try takeError()
        state.withLock { state in
            state.updatedDetails.append((spaceID: spaceID, name: name, topic: topic))
            if let idx = state.spaces.firstIndex(where: { $0.id == spaceID }) {
                let s = state.spaces[idx]
                state.spaces[idx] = SpaceSummary(
                    id: s.id, name: name ?? s.name, topic: topic ?? s.topic, avatar: s.avatar, canonicalAlias: s.canonicalAlias,
                    membership: s.membership, memberCount: s.memberCount, childRoomIDs: s.childRoomIDs,
                    subSpaceIDs: s.subSpaceIDs, isTopLevel: s.isTopLevel, canManageChildren: s.canManageChildren,
                    capabilities: s.capabilities, inviter: s.inviter
                )
            }
        }
    }

    public func updateSpaceAvatar(_ spaceID: RoomID, mimeType: String, data: Data) async throws(HaloError) {
        try takeError()
        state.withLock { $0.updatedAvatars.append((spaceID: spaceID, mimeType: mimeType, size: data.count)) }
    }

    public func inviteUser(_ userID: UserID, to spaceID: RoomID) async throws(HaloError) {
        try takeError()
        state.withLock { $0.invitedUsers.append((userID: userID, spaceID: spaceID)) }
    }

    public func addChild(_ childID: RoomID, to spaceID: RoomID, suggested: Bool) async throws(HaloError) {
        try takeError()
        state.withLock { state in
            state.addedChildren.append((childID: childID, spaceID: spaceID, suggested: suggested))
            if var pages = state.hierarchies[spaceID], !pages.isEmpty {
                var items = pages[0].items
                items.append(SpaceHierarchyItem(id: childID, name: childID.rawValue, isSuggested: suggested, membership: .joined, via: Self.via(for: childID)))
                pages[0] = SpaceHierarchyPage(spaceID: spaceID, items: items, nextBatch: pages[0].nextBatch)
                state.hierarchies[spaceID] = pages
            } else {
                state.hierarchies[spaceID] = [SpaceHierarchyPage(
                    spaceID: spaceID,
                    items: [SpaceHierarchyItem(id: childID, name: childID.rawValue, isSuggested: suggested, membership: .joined, via: Self.via(for: childID))]
                )]
            }
        }
    }

    private static func via(for roomID: RoomID) -> [String] {
        guard let colon = roomID.rawValue.firstIndex(of: ":") else { return [] }
        let server = String(roomID.rawValue[roomID.rawValue.index(after: colon)...])
        return server.isEmpty ? [] : [server]
    }

    public func setChildSuggested(_ childID: RoomID, in spaceID: RoomID, suggested: Bool, via: [String], order: String?) async throws(HaloError) {
        try takeError()
        state.withLock { state in
            state.suggestedUpdates.append((childID: childID, spaceID: spaceID, suggested: suggested, via: via, order: order))
            guard var pages = state.hierarchies[spaceID], !pages.isEmpty else { return }
            let items = pages[0].items.map { item -> SpaceHierarchyItem in
                guard item.id == childID else { return item }
                return SpaceHierarchyItem(
                    id: item.id, name: item.name, topic: item.topic, avatar: item.avatar, canonicalAlias: item.canonicalAlias,
                    isSpace: item.isSpace, isSuggested: suggested, membership: item.membership, memberCount: item.memberCount,
                    joinRule: item.joinRule, via: via.isEmpty ? item.via : via, childrenCount: item.childrenCount, order: order ?? item.order
                )
            }
            pages[0] = SpaceHierarchyPage(spaceID: spaceID, items: items, nextBatch: pages[0].nextBatch)
            state.hierarchies[spaceID] = pages
        }
    }

    public func removeChild(_ childID: RoomID, from spaceID: RoomID) async throws(HaloError) {
        try takeError()
        state.withLock { state in
            state.removedChildren.append((childID: childID, spaceID: spaceID))
            guard var pages = state.hierarchies[spaceID], !pages.isEmpty else { return }
            let items = pages[0].items.filter { $0.id != childID }
            pages[0] = SpaceHierarchyPage(spaceID: spaceID, items: items, nextBatch: pages[0].nextBatch)
            state.hierarchies[spaceID] = pages
        }
    }
}
