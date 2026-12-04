import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// `CoinLedgerSourcePort` and `CoinTransportPort` in memory: `read` answers what was set for a ledger, `send` records.
public final class FakeCoinLedgerSource: CoinLedgerSourcePort, CoinTransportPort {
    private struct State {
        var reads: [EventID: CoinLedgerRead] = [:]
        var error: HaloError?
        var readCalls: [EventID] = []
        var sent: [(CoinOutgoing, RoomID)] = []
        var sendError: HaloError?
        var notices: [(CoinNotice, RoomID)] = []
    }

    private let state = Mutex(State())
    public init() {}

    public func set(_ read: CoinLedgerRead, for ledger: EventID) { state.withLock { $0.reads[ledger] = read } }
    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }
    public func failSends(with error: HaloError?) { state.withLock { $0.sendError = error } }
    public var readCalls: [EventID] { state.withLock { $0.readCalls } }
    public var notices: [(notice: CoinNotice, room: RoomID)] { state.withLock { $0.notices.map { ($0.0, $0.1) } } }
    public var sent: [(event: CoinOutgoing, room: RoomID)] { state.withLock { $0.sent.map { ($0.0, $0.1) } } }

    public func read(ledger: EventID, in room: RoomID) async throws(HaloError) -> CoinLedgerRead {
        let (read, error) = state.withLock { state in
            state.readCalls.append(ledger)
            return (state.reads[ledger], state.error)
        }
        if let error { throw error }
        return read ?? CoinLedgerRead(genesis: nil, events: [])
    }

    public func send(_ event: CoinOutgoing, to room: RoomID) async throws(HaloError) {
        let error = state.withLock { state -> HaloError? in
            if let error = state.sendError { return error }
            state.sent.append((event, room))
            return nil
        }
        if let error { throw error }
    }

    public func notify(_ notice: CoinNotice, in room: RoomID) async throws(HaloError) {
        if let error = state.withLock({ $0.sendError }) { throw error }
        state.withLock { $0.notices.append((notice, room)) }
    }
}
