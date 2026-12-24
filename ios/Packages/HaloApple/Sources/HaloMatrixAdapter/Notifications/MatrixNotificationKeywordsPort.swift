import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `NotificationKeywordsPort` over the push-rules API: `content` rules whose rule ID is the keyword, as Element writes them.
/// The pinned SDK's `NotificationSettings` can only tell that keyword rules exist (`containsKeywordsRules`), not list, add or
/// delete them.
public final class MatrixNotificationKeywordsPort: NotificationKeywordsPort {
    private let session: MatrixSessionPort
    private let api: ClientServerAPI

    public init(session: MatrixSessionPort) {
        self.session = session
        self.api = ClientServerAPI()
    }

    public func keywords() async throws(HaloError) -> [String] {
        let response = try await send(.get, "pushrules/")
        try Self.check(response)
        return Self.parseKeywords(response.data)
    }

    public func add(_ keyword: String) async throws(HaloError) {
        // Same rule ID again replaces the rule, so adding twice is harmless; a different case is a different ID, so look first.
        if try await keywords().contains(where: { $0.caseInsensitiveCompare(keyword) == .orderedSame }) { return }
        let body: [String: Any] = [
            "pattern": keyword,
            "actions": ["notify", ["set_tweak": "sound", "value": "default"], ["set_tweak": "highlight"]],
        ]
        try Self.check(try await send(.put, Self.rulePath(keyword), body: body))
    }

    public func remove(_ keyword: String) async throws(HaloError) {
        // The rule ID is the keyword as it was added, which may differ in case from what the caller has.
        let stored = try await keywords().filter { $0.caseInsensitiveCompare(keyword) == .orderedSame }
        for id in stored {
            let response = try await send(.delete, Self.rulePath(id))
            if response.status != 404 { try Self.check(response) }
        }
    }

    // MARK: Requests and parsing

    static func rulePath(_ ruleID: String) -> String {
        "pushrules/global/content/" + (ruleID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ruleID)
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

    private static func check(_ response: ClientServerAPI.Response) throws(HaloError) {
        guard (200..<300).contains(response.status) else { throw ClientServerAPI.error(status: response.status, code: "PUSHRULES_HTTP") }
    }

    private func send(_ method: ClientServerAPI.Method, _ path: String, body: [String: Any]? = nil) async throws(HaloError) -> ClientServerAPI.Response {
        try await api.send(method, .init(try await session.signedInClient()), path, body: body)
    }
}
