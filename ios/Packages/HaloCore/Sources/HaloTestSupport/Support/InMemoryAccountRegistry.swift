import Foundation
import HaloDomain
import Synchronization

/// `AccountRegistryPort` in memory.
public final class InMemoryAccountRegistry: AccountRegistryPort {
    private let stored: Mutex<AccountRegistry>

    public init(_ registry: AccountRegistry = AccountRegistry()) { stored = Mutex(registry) }

    public func load() -> AccountRegistry { stored.withLock { $0 } }
    public func save(_ registry: AccountRegistry) { stored.withLock { $0 = registry } }
}
