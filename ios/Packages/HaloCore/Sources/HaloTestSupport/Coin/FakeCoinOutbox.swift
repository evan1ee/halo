import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// `CoinOutboxPort` in memory; `fail` makes every call throw (a locked phone).
public final class FakeCoinOutbox: CoinOutboxPort {
    private struct Key: Hashable { let room: RoomID; let ledger: EventID }
    private let state = Mutex<(entries: [Key: CoinOutboxEntry], error: HaloError?)>(([:], nil))
    public init() {}

    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }
    public var entries: [CoinOutboxEntry] { state.withLock { Array($0.entries.values) } }

    public func outbox(ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinOutboxEntry? {
        let (entry, error) = state.withLock { ($0.entries[Key(room: room, ledger: ledger)], $0.error) }
        if let error { throw error }
        return entry
    }

    public func record(_ entry: CoinOutboxEntry) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.entries[Key(room: entry.room, ledger: entry.ledger)] = entry }
    }

    public func removeOutbox(ledger: EventID, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        _ = state.withLock { $0.entries.removeValue(forKey: Key(room: room, ledger: ledger)) }
    }
}
