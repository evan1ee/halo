import Foundation

/// Room versions reported by `GET /_matrix/client/v3/capabilities` under `m.room_versions`.
public struct RoomVersionCapabilities: Sendable, Equatable {
    public let defaultVersion: String
    public let stableVersions: [String]
    public let unstableVersions: [String]

    public init(defaultVersion: String, stableVersions: [String], unstableVersions: [String] = []) {
        self.defaultVersion = defaultVersion
        self.stableVersions = stableVersions
        self.unstableVersions = unstableVersions
    }
}

/// Pure rules for choosing a target room version during a room upgrade.
public enum RoomUpgradePolicy {
    /// Stable target versions excluding `current`, sorted numerically descending (numeric versions before non-numeric).
    public static func candidateVersions(current: String?, capabilities: RoomVersionCapabilities?) -> [String] {
        let pool = capabilities?.stableVersions ?? ["12", "11", "10"]
        var seen = Set<String>()
        return pool
            .filter { $0 != current && seen.insert($0).inserted }
            .sorted { lhs, rhs in
                switch (Int(lhs), Int(rhs)) {
                case (let l?, let r?): l > r
                case (_?, nil): true
                case (nil, _?): false
                case (nil, nil): lhs.localizedStandardCompare(rhs) == .orderedDescending
                }
            }
    }

    /// Server's default version when it is a valid upgrade target, otherwise the highest candidate version.
    public static func recommendedTarget(current: String?, capabilities: RoomVersionCapabilities?) -> String? {
        let candidates = candidateVersions(current: current, capabilities: capabilities)
        if let defaultVersion = capabilities?.defaultVersion, candidates.contains(defaultVersion) {
            return defaultVersion
        }
        return candidates.first
    }

    /// Trims and validates a manually typed room version identifier.
    public static func validatedCustomVersion(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 32,
              !trimmed.contains(where: \.isWhitespace) else { return nil }
        return trimmed
    }
}
