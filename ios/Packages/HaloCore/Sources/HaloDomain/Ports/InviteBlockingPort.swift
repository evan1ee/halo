import HaloFoundation

/// Whether the account's homeserver turns away invitations, as the server itself holds it.
public enum InviteBlocking: Sendable, Equatable {
    /// The server doesn't say it enforces the setting. It would store it all the same and let every invitation through.
    case unsupported
    case off
    case on
    /// Another app stored a rule Halo doesn't know. By the Matrix spec a server that doesn't know it either lets invitations through.
    case otherRule
}

/// The account's invitation setting (`m.invite_permission_config`, Matrix 1.18). The homeserver enforces it, for all devices.
public protocol InviteBlockingPort: Sendable {
    /// What the server holds now. Throws when it can't be asked: an unknown setting is never reported as on or off.
    func state() async throws(HaloError) -> InviteBlocking

    /// Changes the setting and returns what the server holds afterwards.
    /// Throws `.unsupported("INVITE_BLOCKING")`, storing nothing, when the server doesn't enforce it.
    func setBlocked(_ blocked: Bool) async throws(HaloError) -> InviteBlocking

    /// Yields once when it starts listening, then whenever the setting may have changed, also on another device.
    /// Only a hint to ask for `state()` again.
    func changes() -> AsyncStream<Void>
}
