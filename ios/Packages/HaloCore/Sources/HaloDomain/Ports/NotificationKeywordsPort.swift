import Foundation
import HaloFoundation

/// The user's own notification keywords: Matrix push rules of kind `content` that the user created, kept on the server so
/// every app of the account follows them (SETTINGS §3 → Notifications; ROADMAP M20-14; ADR-0026). The server's built-in content
/// rule for the user's name is not a keyword and is never listed.
public protocol NotificationKeywordsPort: Sendable {
    /// The user's keywords as typed, in the order the server returns them.
    func keywords() async throws(HaloError) -> [String]

    /// Adds a keyword (already checked by `NotificationKeywordPolicy`). Adding one that exists, ignoring case, changes nothing.
    func add(_ keyword: String) async throws(HaloError)

    /// Removes a keyword. Removing one that is already gone is not an error.
    func remove(_ keyword: String) async throws(HaloError)
}

/// What a keyword may be. Matching is the server's (Matrix spec, `content` rules): case-insensitive, whole words, on the
/// message text; `*` and `?` are wildcards there, so they are not allowed in what a person types.
public enum NotificationKeywordPolicy {
    public static let maximumLength = 64
    public static let maximumCount = 25

    public enum Problem: Error, Sendable, Equatable {
        case empty, tooLong, wildcard, duplicate, tooMany
    }

    /// The keyword to store (surrounding white space removed) or why it can't be added.
    public static func check(_ raw: String, existing: [String]) -> Result<String, Problem> {
        let keyword = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if keyword.isEmpty { return .failure(.empty) }
        if keyword.count > maximumLength { return .failure(.tooLong) }
        if keyword.contains("*") || keyword.contains("?") { return .failure(.wildcard) }
        if existing.contains(where: { $0.caseInsensitiveCompare(keyword) == .orderedSame }) { return .failure(.duplicate) }
        if existing.count >= maximumCount { return .failure(.tooMany) }
        return .success(keyword)
    }
}
