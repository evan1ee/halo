import HaloFoundation

/// The new device's side of a QR sign-in: another device that is signed in approves it and hands over the encryption keys.
public protocol QRSignInPort: Sendable {
    /// Runs one attempt until this device is signed in **and** verified. `server` hosts the exchange when this device shows the
    /// code; a scanned code names its own. The returned session must be persisted by the caller.
    ///
    /// All or nothing: when it throws, also after the server already granted access, the device is signed out again and its store
    /// is erased. Steps are reported in order. `.cancelled` after `cancelQRSignIn()`.
    func signInWithQR(_ method: QRSignInMethod, on server: ServerDetails?, onStep: @escaping @Sendable (QRSignInStep) -> Void) async throws(HaloError) -> StoredSession
    /// The two digits the other device shows (`.enteringDigits`). A wrong pair ends the attempt.
    func submitQRSignInDigits(_ digits: UInt8) async throws(HaloError)
    func cancelQRSignIn() async
}

extension QRSignInPort {
    public func signInWithQR(_ method: QRSignInMethod, on server: ServerDetails?, onStep: @escaping @Sendable (QRSignInStep) -> Void) async throws(HaloError) -> StoredSession {
        throw .unsupported("QR_SIGN_IN")
    }
    public func submitQRSignInDigits(_ digits: UInt8) async throws(HaloError) { throw .unsupported("QR_SIGN_IN") }
    public func cancelQRSignIn() async {}
}

/// The signed-in device's side: it approves a new device.
public protocol DeviceLinkPort: Sendable {
    /// Whether the account's server can sign devices in with a QR code.
    func isSupported() async -> Bool
    /// Runs one attempt until the new device is signed in and has the encryption keys. `.crypto(.unverifiedDevice)` when this device
    /// isn't verified, `.crypto(.missingKeys)` when it is but doesn't hold them all. After `.approving`, nothing goes on until `approvalPageOpened()`.
    func link(_ method: QRSignInMethod, onStep: @escaping @Sendable (QRSignInStep) -> Void) async throws(HaloError)
    func submitDigits(_ digits: UInt8) async throws(HaloError)
    func approvalPageOpened() async throws(HaloError)
    func cancel() async
}
