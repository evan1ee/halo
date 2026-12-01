import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `NotificationKeywordsPort` over the push-rules API: `content` rules whose rule ID is the keyword, as Element writes them.
/// The pinned SDK's `NotificationSettings` can only tell that keyword rules exist (`containsKeywordsRules`), not list, add or
/// delete them, so this is a documented direct HTTP call (docs/adr/0026-notification-keywords-over-push-rules.md). The access
/// token is read from the client for each call, sent only to the account's own homeserver, and never logged.
public final class MatrixNotificationKeywordsPort: NotificationKeywordsPort {
    private let session: MatrixSessionPort
    private let transport: MatrixDevicesPort.Transport

    public init(session: MatrixSessionPort, transport: @escaping MatrixDevicesPort.Transport = MatrixDevicesPort.urlSession) {
        self.session = session
        self.transport = transport
    }

    public func keywords() async throws(HaloError) -> [String] {
        let (data, status) = try await send("GET", path: "_matrix/client/v3/pushrules/", body: nil)
        try Self.check(status)
        return Self.parseKeywords(data)
    }

    public func add(_ keyword: String) async throws(HaloError) {
        // Same rule ID again replaces the rule, so adding twice is harmless; a different case is a different ID, so look first.
        if try await keywords().contains(where: { $0.caseInsensitiveCompare(keyword) == .orderedSame }) { return }
        let body: [String: Any] = [
            "pattern": keyword,
            "actions": ["notify", ["set_tweak": "sound", "value": "default"], ["set_tweak": "highlight"]],
        ]
        let (_, status) = try await send("PUT", path: Self.rulePath(keyword), body: body)
        try Self.check(status)
    }

    public func remove(_ keyword: String) async throws(HaloError) {
        // The rule ID is the keyword as it was added, which may differ in case from what the caller has.
        let stored = try await keywords().filter { $0.caseInsensitiveCompare(keyword) == .orderedSame }
        for id in stored {
            let (_, status) = try await send("DELETE", path: Self.rulePath(id), body: nil)
            if status != 404 { try Self.check(status) }
        }
    }

    // MARK: Requests and parsing

    static func rulePath(_ ruleID: String) -> String {
        "_matrix/client/v3/pushrules/global/content/" + (ruleID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ruleID)
    }

    /// The patterns of the content rules the user made: not the server's built-in ones (`default`) and not the switched-off ones.
    static func parseKeywords(_ data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let global = root["global"] as? [String: Any], let content = global["content"] as? [[String: Any]] else { return [] }
        return content.compactMap { rule in
            guard (rule["default"] as? Bool) != true, (rule["enabled"] as? Bool) != false else { return nil }
            return (rule["pattern"] as? String) ?? (rule["rule_id"] as? String)
        }
    }

    private static func check(_ status: Int) throws(HaloError) {
        switch status {
        case 200..<300: return
        case 401: throw .unauthorized(soft: false)
        case 403: throw .forbidden
        case 404: throw .notFound
        case 429, 500...599: throw .network(retryable: true)
        default: throw .internal(code: "PUSHRULES_HTTP")
        }
    }

    private func send(_ method: String, path: String, body: [String: Any]?) async throws(HaloError) -> (Data, Int) {
        let client = try await session.signedInClient()
        let sdkSession: Session
        do { sdkSession = try client.session() } catch { throw ErrorMapper.map(error) }
        guard let base = URL(string: sdkSession.homeserverUrl), let scheme = base.scheme, scheme == "https" || scheme == "http",
              let url = URL(string: base.absoluteString.hasSuffix("/") ? base.absoluteString + path : base.absoluteString + "/" + path) else {
            throw .internal(code: "PUSHRULES_URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue("Bearer \(sdkSession.accessToken)", forHTTPHeaderField: "Authorization")  // l10n:exempt: HTTP header
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            do { request.httpBody = try JSONSerialization.data(withJSONObject: body) } catch { throw .internal(code: "PUSHRULES_ENCODE") }
        }
        do { return try await transport(request) } catch { throw ErrorMapper.map(error) }
    }
}
