import HaloFoundation

/// Homeserver registration discovery and UIAA step execution. Implemented by `HaloMatrixAdapter`; faked in `HaloTestSupport`.
public protocol RegistrationPort: Sendable {
    /// Checks how (and whether) new accounts may be created on `server`.
    func probe(on server: ServerDetails) async throws(HaloError) -> RegistrationProbe

    /// Returns `true` if `username` is available on `server`, `false` if already taken.
    func isUsernameAvailable(_ username: String, on server: ServerDetails) async throws(HaloError) -> Bool

    /// Returns whether a registration token is currently valid on `server`.
    func isRegistrationTokenValid(_ token: String, on server: ServerDetails) async throws(HaloError) -> Bool

    /// Requests an email validation token for `m.login.email.identity`.
    func requestEmailToken(
        email: String,
        clientSecret: String,
        sendAttempt: Int,
        on server: ServerDetails
    ) async throws(HaloError) -> EmailValidationToken

    /// Submits one UIAA stage for account creation.
    func submitStage(_ request: RegistrationRequest, on server: ServerDetails) async throws(HaloError) -> RegistrationStepResult
}
