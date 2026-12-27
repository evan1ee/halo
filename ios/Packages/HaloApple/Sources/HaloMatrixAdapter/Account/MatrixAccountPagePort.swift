import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `AccountPagePort` over the SDK's `Client.accountUrl`: the `account_management_uri` of the authorization server's metadata
/// with the page's action. The SDK answers `nil` for an account that didn't sign in through OAuth 2.0.
public final class MatrixAccountPagePort: AccountPagePort {
    private let session: MatrixSessionPort
    private let allowsLocalHTTP: Bool

    /// `allowsLocalHTTP` is for builds that may talk plain `http` to a development server on this computer.
    public init(session: MatrixSessionPort, allowsLocalHTTP: Bool) {
        self.session = session
        self.allowsLocalHTTP = allowsLocalHTTP
    }

    public func address(of page: AccountPage) async throws(HaloError) -> URL? {
        let client = try await session.signedInClient()
        let text: String?
        do { text = try await client.accountUrl(action: Self.action(page)) } catch { throw ErrorMapper.map(error) }
        return text.flatMap { AccountPageAddress.url($0, allowsLocalHTTP: allowsLocalHTTP) }
    }

    static func action(_ page: AccountPage) -> AccountManagementAction {
        switch page {
        case .profile: .profile
        case .devices: .devicesList
        case .device(let id): .deviceView(deviceId: id)
        case .deactivate: .accountDeactivate
        }
    }
}
