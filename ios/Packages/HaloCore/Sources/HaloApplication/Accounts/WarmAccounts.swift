import HaloDomain
import HaloFoundation

/// Which accounts keep an open SDK client (ADR-0031, Q-MA-2): the most recently used ones, at most `limit`. Switching to a
/// warm account reuses its client; one beyond the limit is closed (its files stay) and restored when it is next used.
public struct WarmAccounts: Sendable, Equatable {
    public static let limit = 3

    /// Most recently used first.
    public private(set) var order: [AccountID] = []
    private let limit: Int

    public init(limit: Int = WarmAccounts.limit) { self.limit = max(1, limit) }

    /// Marks `account` as just used; returns the accounts to close, least recently used first.
    public mutating func use(_ account: AccountID) -> [AccountID] {
        order.removeAll { $0 == account }
        order.insert(account, at: 0)
        guard order.count > limit else { return [] }
        let closed = Array(order[limit...].reversed())
        order.removeLast(order.count - limit)
        return closed
    }

    public mutating func remove(_ account: AccountID) { order.removeAll { $0 == account } }

    public func contains(_ account: AccountID) -> Bool { order.contains(account) }
}
