import Foundation
import HaloFoundation

/// Registers this device's APNs token with the homeserver as an HTTP pusher (docs/matrix/PUSH_NOTIFICATIONS.md §2).
/// Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`. Pushes are hints only (D65): the payload carries
/// no badge and no message content.
public protocol PushPort: Sendable {
    /// Registers (or refreshes) the pusher for the signed-in account. `gatewayURL` is the push gateway's notify endpoint
    /// as the homeserver reaches it. `accountTag` (the account's directory hash, never the raw user ID) goes into the
    /// pusher's default payload as `halo_account`, so the extension and the app know which account a push is for
    /// (ADR-0031). The pusher is added next to other accounts' pushers for the same token, never replacing them.
    /// Throws `.unauthorized` without a session.
    func register(deviceToken: Data, appID: String, gatewayURL: URL, deviceName: String, accountTag: String?) async throws(HaloError)

    /// Removes this device's pusher from the homeserver (sign-out); the homeserver stops pushing to the token.
    func unregister(deviceToken: Data, appID: String) async throws(HaloError)
}

/// Keys Halo puts in a push payload besides `room_id` and `event_id` (ADR-0031).
public enum PushPayloadKey {
    /// The account the push is for: its directory hash (hex), never the user ID. Absent in pushes from pushers registered
    /// before ADR-0031 and in count-only pushes.
    public static let account = "halo_account"
}
