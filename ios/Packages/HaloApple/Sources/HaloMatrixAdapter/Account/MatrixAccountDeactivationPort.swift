import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `AccountDeactivationPort` over `POST /_matrix/client/v3/account/deactivate` with password UIAA.
/// Passwords live in memory only for the request, are sent only to the account's own homeserver, and are never logged.
public final class MatrixAccountDeactivationPort: AccountDeactivationPort {
    private let session: MatrixSessionPort
    private let api: ClientServerAPI

    public init(session: MatrixSessionPort) {
        self.session = session
        self.api = ClientServerAPI()
    }

    init(session: MatrixSessionPort, fetch: @escaping ClientServerAPI.Fetch) {
        self.session = session
        self.api = ClientServerAPI(fetch: fetch)
    }

    public func canDeactivateInApp() async -> Bool {
        guard let client = try? await session.signedInClient(), let sdkSession = try? client.session() else { return false }  // best-effort: read-only capability check; caller falls back to safe default
        return sdkSession.oauthData == nil
    }

    public func deactivate(password: String, erase: Bool) async throws(HaloError) {
        let client = try await session.signedInClient()
        let sdkSession: Session
        do { sdkSession = try client.session() } catch { throw ErrorMapper.map(error) }
        guard sdkSession.oauthData == nil else { throw .unsupported("ACCOUNT_MANAGED_EXTERNALLY") }
        try await Self.deactivate(access: .init(client), api: api, password: password, erase: erase)
    }

    static func deactivate(
        access: ClientServerAPI.Access,
        api: ClientServerAPI,
        password: String,
        erase: Bool
    ) async throws(HaloError) {
        try await api.postWithPassword(access, "account/deactivate", body: ["erase": erase], password: password)
    }
}
