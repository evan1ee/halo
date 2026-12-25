import HaloFoundation

/// Whose identity can't be relied on now. The SDK forgets a change when the old identity comes back, and doesn't say which one an
/// event was sent with. A server could swap an identity, send in its name and swap it back; so a change seen once counts until the
/// person accepts it.
public protocol IdentityChangePort: Sendable {
    /// The contacts whose changed identity wasn't accepted, and the account itself while this device isn't verified: then its own identity
    /// is only what the server says. Follows `rooms` from now on. Throws `.storage(.unavailable)` when it can't tell.
    func unaccepted(in rooms: Set<RoomID>) async throws(HaloError) -> Set<UserID>
    /// Whether the account's identity signed this device: others count nothing it sends otherwise.
    func isThisDeviceVerified() async -> Bool
    /// The followed rooms, each time an answer may have changed.
    func changes() -> AsyncStream<Set<RoomID>>
}

extension IdentityChangePort {
    /// Throws `DEVICE_NOT_VERIFIED` before something is sent that others count only from a sender they can tell.
    public func requireProof(roomIsEncrypted: Bool) async throws(HaloError) {
        guard roomIsEncrypted, await !isThisDeviceVerified() else { return }
        throw .invalidInput("DEVICE_NOT_VERIFIED")
    }
}

/// Keeps the changes across restarts. Implemented by `IdentityChangeStore`.
public protocol IdentityChangeStorePort: Sendable {
    func load() async throws(HaloError) -> [UserID: Set<RoomID>]
    func add(_ user: UserID, in room: RoomID) async throws(HaloError)
    func remove(_ user: UserID) async throws(HaloError)
}
