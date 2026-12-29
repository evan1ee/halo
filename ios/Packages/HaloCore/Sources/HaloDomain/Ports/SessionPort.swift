import Foundation
import HaloFoundation

/// Authentication and the session lifecycle. Implemented by
/// `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol SessionPort: QRSignInPort {
    /// Resolves a server name, homeserver URL or user ID to a homeserver and its login methods.
    /// Throws `.network`, `.notFound` (no homeserver there) or `.invalidInput`.
    func loginDetails(server: String) async throws(HaloError) -> ServerDetails

    /// Signs in with a password on a server returned by `loginDetails`. Wrong credentials throw
    /// `.unauthorized(soft: false)`. The returned session must be persisted by the caller.
    func loginPassword(_ credentials: PasswordCredentials, on server: ServerDetails) async throws(HaloError) -> StoredSession

    /// Starts an OIDC / OAuth 2.0 login flow on `server` and returns the authorization URL to open in
    /// `ASWebAuthenticationSession`.
    func oauthURL(on server: ServerDetails) async throws(HaloError) -> URL

    /// Starts an OIDC / OAuth 2.0 login or account-creation flow on `server` and returns the authorization URL to open in
    /// `ASWebAuthenticationSession`.
    func oauthURL(on server: ServerDetails, createAccount: Bool) async throws(HaloError) -> URL

    /// Completes an OIDC / OAuth 2.0 login flow with the redirect callback URL returned by `ASWebAuthenticationSession`.
    /// The returned session must be persisted by the caller.
    func completeOAuth(callbackURL: URL) async throws(HaloError) -> StoredSession

    /// Cancels an in-progress OIDC / OAuth 2.0 login flow and cleans up its temporary store.
    func abortOAuth() async

    /// Restores a persisted session without user interaction; works offline. A rejected session
    /// throws `.unauthorized(soft:)`.
    func restore(_ session: StoredSession) async throws(HaloError)

    /// Signs out on the server and deletes the adapter's per-account stores.
    /// Local data is removed even if the server can't be reached; that case still throws `.network`.
    func logout() async throws(HaloError)

    /// Drops the client and deletes the adapter's per-account stores without calling server logout
    /// (for example after the server has already deactivated the account).
    func purgeLocalSession() async

    /// SDK-originated session changes. Snapshot semantics are not needed: every event matters, so
    /// the stream is lossless.
    func sessionUpdates() -> AsyncStream<SessionEvent>
}

extension SessionPort {
    public func oauthURL(on server: ServerDetails) async throws(HaloError) -> URL {
        throw .unsupported("NO_OIDC_LOGIN")
    }

    public func oauthURL(on server: ServerDetails, createAccount: Bool) async throws(HaloError) -> URL {
        if createAccount {
            throw .unsupported("NO_OIDC_REGISTRATION")
        }
        return try await oauthURL(on: server)
    }

    public func completeOAuth(callbackURL: URL) async throws(HaloError) -> StoredSession {
        throw .unsupported("NO_OIDC_LOGIN")
    }

    public func abortOAuth() async {}

    public func purgeLocalSession() async {
        try? await logout()  // best-effort: removes local store when session already invalidated
    }
}
