import Foundation

/// A room's `m.room.server_acl` state event.
public struct RoomServerACL: Sendable, Equatable {
    public var allow: [String]
    public var deny: [String]
    public var allowIPLiterals: Bool
    /// `false` when the room has no `m.room.server_acl` event yet (all servers are allowed by default).
    public let isConfigured: Bool

    public static let defaultUnconfigured = RoomServerACL(
        allow: ["*"],
        deny: [],
        allowIPLiterals: true,
        isConfigured: false
    )

    public init(allow: [String], deny: [String], allowIPLiterals: Bool, isConfigured: Bool = true) {
        self.allow = allow
        self.deny = deny
        self.allowIPLiterals = allowIPLiterals
        self.isConfigured = isConfigured
    }
}

/// Matrix server ACL evaluation and lockout-prevention rules.
public enum RoomServerACLPolicy {
    public enum ValidationIssue: Sendable, Equatable {
        case emptyAllowList
        case locksOutOwnServer(String)
        case invalidPattern(String)
    }

    /// Trims and lowercases a server name or glob pattern; returns `nil` if empty or containing whitespace.
    public static func normalizedPattern(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        return trimmed
    }

    /// Case-insensitive Matrix glob match supporting `*` (0+ chars) and `?` (1 char).
    /// Uses an iterative two-pointer algorithm to avoid regex backtracking.
    public static func matches(server: String, pattern: String) -> Bool {
        let text = Array(server.lowercased().utf8)
        let pat = Array(pattern.lowercased().utf8)
        let star = UInt8(ascii: "*")
        let question = UInt8(ascii: "?")

        var ti = 0
        var pi = 0
        var lastStar = -1
        var matchIndex = 0

        while ti < text.count {
            if pi < pat.count && (pat[pi] == question || pat[pi] == text[ti]) {
                ti += 1
                pi += 1
            } else if pi < pat.count && pat[pi] == star {
                lastStar = pi
                matchIndex = ti
                pi += 1
            } else if lastStar != -1 {
                pi = lastStar + 1
                matchIndex += 1
                ti = matchIndex
            } else {
                return false
            }
        }
        while pi < pat.count && pat[pi] == star { pi += 1 }
        return pi == pat.count
    }

    /// Detects IPv4 (with optional `:port`) and IPv6 literals (`[...]` with optional `:port` or bare IPv6 with 2+ colons).
    public static func isIPLiteral(_ server: String) -> Bool {
        let value = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return false }

        if value.hasPrefix("[") {
            return value.contains("]")
        }
        let colonCount = value.filter { $0 == ":" }.count
        if colonCount >= 2 {
            return true
        }
        let host = value.split(separator: ":", maxSplits: 1).first.map(String.init) ?? value
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        guard octets.count == 4 else { return false }
        return octets.allSatisfy { part in
            guard !part.isEmpty, part.count <= 3, let number = Int(part) else { return false }
            return (0...255).contains(number)
        }
    }

    /// Matrix server ACL evaluation order: IP-literal check, then deny list, then allow list.
    public static func isServerAllowed(_ server: String, by acl: RoomServerACL) -> Bool {
        if !acl.allowIPLiterals && isIPLiteral(server) { return false }
        if acl.deny.contains(where: { matches(server: server, pattern: $0) }) { return false }
        return acl.allow.contains(where: { matches(server: server, pattern: $0) })
    }

    /// Returns validation errors that must block saving to prevent permanently locking the room or own server.
    public static func validationIssues(for acl: RoomServerACL, ownServer: String?) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        for pattern in acl.allow + acl.deny where normalizedPattern(pattern) == nil {
            let issue = ValidationIssue.invalidPattern(pattern)
            if !issues.contains(issue) { issues.append(issue) }
        }
        if acl.allow.isEmpty {
            issues.append(.emptyAllowList)
        } else if let ownServer, !ownServer.isEmpty, !isServerAllowed(ownServer, by: acl) {
            issues.append(.locksOutOwnServer(ownServer))
        }
        return issues
    }
}
