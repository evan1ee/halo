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
}
