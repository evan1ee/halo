import HaloFoundation

/// Permanently deactivating the signed-in Matrix account on its homeserver.
public protocol AccountDeactivationPort: Sendable {
    /// Whether this account can be deactivated directly in Halo (`false` for OIDC-managed accounts).
    func canDeactivateInApp() async -> Bool

    /// Deactivates the signed-in account, proving `password` via UIAA. When `erase` is `true`, asks the server to erase
    /// the user's messages and personal data where supported.
    /// Throws `.invalidInput("CURRENT_PASSWORD")` when `password` is wrong and `.unsupported("ACCOUNT_MANAGED_EXTERNALLY")`
    /// for OIDC accounts.
    func deactivate(password: String, erase: Bool) async throws(HaloError)
}
