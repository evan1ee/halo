import HaloFoundation

/// Browsing public rooms on the user's homeserver or a federated server (`POST /_matrix/client/v3/publicRooms`).
public protocol PublicRoomsPort: Sendable {
    func listPublicRooms(_ query: PublicRoomsQuery) async throws(HaloError) -> PublicRoomsPage
}
