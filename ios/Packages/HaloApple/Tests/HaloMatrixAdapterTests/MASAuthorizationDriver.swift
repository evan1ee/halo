import Foundation
import HaloTestSupport

/// Signs a person in on MAS's own web pages without a browser (M18-6, V-OIDC-1): follows the SDK's authorization URL, posts the
/// username and password of a MAS test user to the login page, accepts the consent page, and stops at the redirect to the app's
/// callback scheme, which it returns instead of opening. The app does the same with `ASWebAuthenticationSession`; this is its
/// stand-in for contract tests. Test support only: never ships in the app.
struct MASAuthorizationDriver: Sendable {
    let username: String
    let password: String

    /// Pages visited before giving up: login, consent and the redirects in between are about six.
    private static let maxHops = 12

    /// The callback URL (`one.mbm.halo:/oauth/callback?…` or `#…`) the authorization server redirects to.
    func authorize(_ authorizationURL: URL) async throws -> URL {
        let configuration = URLSessionConfiguration.ephemeral  // its own cookie jar: the MAS session and CSRF cookies
        configuration.httpCookieAcceptPolicy = .always
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: authorizationURL)
        var submitted = Set<String>()
        for _ in 0..<Self.maxHops {
            let (data, response) = try await session.data(for: request, delegate: StopAtRedirect())
            guard let http = response as? HTTPURLResponse, let page = http.url else {
                throw ContractViolation("authorization: not an HTTP response")
            }
            if (300..<400).contains(http.statusCode) {
                guard let location = http.value(forHTTPHeaderField: "Location"), let next = URL(string: location, relativeTo: page)?.absoluteURL else {
                    throw ContractViolation("authorization: redirect without a location from \(page.path)")
                }
                if let scheme = next.scheme?.lowercased(), scheme != "http", scheme != "https" { return next }
                request = URLRequest(url: next)
                continue
            }
            guard http.statusCode == 200 else { throw ContractViolation("authorization: HTTP \(http.statusCode) at \(page.path)") }
            let html = String(decoding: data, as: UTF8.self)
            guard let csrf = html.firstMatch(of: #/name="csrf" value="([^"]+)"/#).map({ String($0.output.1) }) else {
                throw ContractViolation("authorization: no CSRF token on \(page.path)")
            }
            // One submission per page, so a rejected password fails here instead of looping.
            guard submitted.insert(page.absoluteString).inserted else {
                throw ContractViolation("authorization: \(page.path) was shown again after submitting it (wrong credentials?)")
            }
            if html.contains(#"name="password""#) {
                request = Self.post(page, ["csrf": csrf, "username": username, "password": password])
            } else if page.path.hasPrefix("/consent") {
                request = Self.post(page, ["csrf": csrf])
            } else {
                throw ContractViolation("authorization: unexpected page \(page.path)")
            }
        }
        throw ContractViolation("authorization: no callback after \(Self.maxHops) pages")
    }

    private static func post(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        request.httpBody = Data(
            fields.map { key, value in "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "")" }
                .sorted().joined(separator: "&").utf8)
        return request
    }
}

/// Returns a redirect response as it is instead of following it: the last hop goes to a URL scheme only the app opens.
private final class StopAtRedirect: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? { nil }
}
