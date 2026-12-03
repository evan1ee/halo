import Foundation
import HaloDomain

/// `AccountRegistryPort` in the App Group's defaults, so the notification and share extensions see the accounts and the
/// active one (ADR-0031). JSON under one key; the app is the only writer.
public struct AccountRegistryStore: AccountRegistryPort {
    static let key = "accountRegistry.v1"
    private let suiteName: String?

    /// - Parameter suiteName: the App Group (`group.<namespace>`); `nil` uses the standard defaults (tests, unsigned builds).
    public init(suiteName: String?) { self.suiteName = suiteName }

    private var defaults: UserDefaults? { suiteName.map { UserDefaults(suiteName: $0) } ?? .standard }

    public func load() -> AccountRegistry {
        guard let data = defaults?.data(forKey: Self.key),
              let registry = try? JSONDecoder().decode(AccountRegistry.self, from: data)  // best-effort: an unreadable registry is rebuilt from the sessions at the next ready
        else { return AccountRegistry() }
        return registry
    }

    public func save(_ registry: AccountRegistry) {
        guard let data = try? JSONEncoder().encode(registry) else { return }  // best-effort: plain value types always encode
        defaults?.set(data, forKey: Self.key)
    }
}
