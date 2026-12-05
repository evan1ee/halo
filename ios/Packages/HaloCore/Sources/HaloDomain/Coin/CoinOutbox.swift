import Foundation
import HaloFoundation

/// The one chain entry a coordinator device has queued for a ledger and not yet seen on the chain (docs/coin/CLIENT.md §6). Kept
/// with its exact content, so a re-send is the same event (same hash: a `duplicate` at worst) and nothing new is decided while
/// it is in flight, even after a restart.
public struct CoinOutboxEntry: Sendable, Equatable {
    public let room: RoomID
    public let ledger: EventID
    public let seq: Int64
    public let hash: String
    public let outgoing: CoinOutgoing
    /// Milliseconds since 1970 of the last send.
    public var sentAt: Int64

    public init(room: RoomID, ledger: EventID, seq: Int64, hash: String, outgoing: CoinOutgoing, sentAt: Int64) {
        self.room = room
        self.ledger = ledger
        self.seq = seq
        self.hash = hash
        self.outgoing = outgoing
        self.sentAt = sentAt
    }
}

/// Where outbox entries are kept: `coin_outbox` in the account's search index file (`SearchIndexStore`), faked in
/// `HaloTestSupport`. Throws `.storage(.unavailable)` while the file can't be opened; nothing is sent then.
public protocol CoinOutboxPort: Sendable {
    func outbox(ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinOutboxEntry?
    /// Inserts or replaces the ledger's entry.
    func record(_ entry: CoinOutboxEntry) async throws(HaloError)
    func removeOutbox(ledger: EventID, in room: RoomID) async throws(HaloError)
}
