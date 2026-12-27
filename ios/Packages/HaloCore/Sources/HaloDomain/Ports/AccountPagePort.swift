import Foundation
import HaloFoundation

/// A page of the account's website, where people who sign in through the browser manage their account.
public enum AccountPage: Sendable, Hashable {
    case profile
    /// Every place the account is signed in.
    case devices
    /// One of them, by device ID.
    case device(String)
    /// Deactivating the account on the identity provider's website.
    case deactivate
}

public protocol AccountPagePort: Sendable {
    /// Where `page` is; `nil` when the account has no such website (it signs in with a password on its homeserver) or its
    /// server names none, or one that isn't safe to open.
    func address(of page: AccountPage) async throws(HaloError) -> URL?
}

/// Which addresses given by a server may be opened as an account page.
public enum AccountPageAddress {
    /// `text` as an address to open, or `nil`: the person signs in on that page, so it has to be `https` and must not carry
    /// a login of its own. `allowsLocalHTTP` also lets in plain `http` to this computer, for the development server.
    public static func url(_ text: String, allowsLocalHTTP: Bool = false) -> URL? {
        guard let parts = URLComponents(string: text), let host = parts.host?.lowercased(), !host.isEmpty,
              parts.user == nil, parts.password == nil else { return nil }
        switch parts.scheme?.lowercased() {
        case "https": return parts.url
        case "http" where allowsLocalHTTP && isThisComputer(host): return parts.url
        default: return nil
        }
    }

    private static func isThisComputer(_ host: String) -> Bool {
        ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host) || host.hasSuffix(".localhost")
    }
}
