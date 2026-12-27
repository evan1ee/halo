import Foundation
import HaloFoundation

/// Reads and interacts with Matrix Spaces (`m.space`, `m.space.child`). Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol SpacePort: Sendable {
    /// Returns joined and invited Spaces known to the current account.
    func spaces() async throws(HaloError) -> [SpaceSummary]

    /// Fetches one page of a Space's direct children from the server hierarchy endpoint.
    func hierarchy(
        spaceID: RoomID,
        from nextBatch: String?,
        limit: Int,
        suggestedOnly: Bool
    ) async throws(HaloError) -> SpaceHierarchyPage

    func acceptInvite(to spaceID: RoomID) async throws(HaloError)
    func declineInvite(to spaceID: RoomID) async throws(HaloError)
    func leaveSpace(_ spaceID: RoomID) async throws(HaloError)

    // Phase 2: Create & Manage Spaces
    func createSpace(name: String, topic: String?, isPublic: Bool, invite: [UserID]) async throws(HaloError) -> RoomID
    func updateSpace(_ spaceID: RoomID, name: String?, topic: String?) async throws(HaloError)
    func updateSpaceAvatar(_ spaceID: RoomID, mimeType: String, data: Data) async throws(HaloError)
    func inviteUser(_ userID: UserID, to spaceID: RoomID) async throws(HaloError)
    func addChild(_ childID: RoomID, to spaceID: RoomID, suggested: Bool) async throws(HaloError)
    func setChildSuggested(_ childID: RoomID, in spaceID: RoomID, suggested: Bool, via: [String], order: String?) async throws(HaloError)
    func removeChild(_ childID: RoomID, from spaceID: RoomID) async throws(HaloError)
}

extension SpacePort {
    public func createSpace(name: String, topic: String?, isPublic: Bool, invite: [UserID]) async throws(HaloError) -> RoomID {
        throw .unsupported("SPACE_MANAGEMENT")
    }

    public func updateSpace(_ spaceID: RoomID, name: String?, topic: String?) async throws(HaloError) {
        throw .unsupported("SPACE_MANAGEMENT")
    }

    public func updateSpaceAvatar(_ spaceID: RoomID, mimeType: String, data: Data) async throws(HaloError) {
        throw .unsupported("SPACE_MANAGEMENT")
    }

    public func inviteUser(_ userID: UserID, to spaceID: RoomID) async throws(HaloError) {
        throw .unsupported("SPACE_MANAGEMENT")
    }

    public func addChild(_ childID: RoomID, to spaceID: RoomID, suggested: Bool) async throws(HaloError) {
        throw .unsupported("SPACE_MANAGEMENT")
    }

    public func setChildSuggested(_ childID: RoomID, in spaceID: RoomID, suggested: Bool, via: [String], order: String?) async throws(HaloError) {
        throw .unsupported("SPACE_MANAGEMENT")
    }

    public func removeChild(_ childID: RoomID, from spaceID: RoomID) async throws(HaloError) {
        throw .unsupported("SPACE_MANAGEMENT")
    }
}
