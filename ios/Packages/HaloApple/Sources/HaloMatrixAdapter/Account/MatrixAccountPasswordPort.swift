import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `AccountPasswordPort` over `POST /_matrix/client/v3/account/password` with password interactive authentication. The SDK has
/// no call for it. The passwords live in memory only for the requests, are sent only to the account's own homeserver, and are
/// never logged.
public final class MatrixAccountPasswordPort: AccountPasswordPort {
    private let session: MatrixSessionPort
    private let api: ClientServerAPI

    public init(session: MatrixSessionPort) {
        self.session = session
        self.api = ClientServerAPI()
    }

    public func canChangePassword() async -> Bool {
        guard let client = try? await session.signedInClient(), let sdkSession = try? client.session() else { return false }  // best-effort: a read; the caller falls back to a default and nothing changes
        return sdkSession.oauthData == nil
    }

    public func changePassword(current: String, new: String) async throws(HaloError) {
        let client = try await session.signedInClient()
        let sdkSession: Session
        do { sdkSession = try client.session() } catch { throw ErrorMapper.map(error) }
        guard sdkSession.oauthData == nil else { throw .unsupported("PASSWORD_MANAGED_EXTERNALLY") }
        try await api.postWithPassword(.init(client), "account/password", body: ["new_password": new, "logout_devices": false], password: current)
    }
}
