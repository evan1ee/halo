import Foundation
import HaloFoundation

/// What the coordinator's device appends next (docs/coin/CLIENT.md §6): the oldest pending intent, settled. Pure, so the same state
/// always gives the same entry and the same hash; a re-send after a restart is then a `duplicate`, not a fork (PROTOCOL §8).
public enum CoinSettler {
    /// An intent is rejected as expired when it expires within this margin, because the server stamps the settlement a moment
    /// after it is decided and the reducer compares that stamp with `expires_at`.
    public static let expiryMargin: Int64 = 60_000

    /// The next settlement for `state`, or nil when there is nothing to settle or this device may not write: only the epoch's
    /// coordinator (`me`, user and device), and only on a `complete` ledger (an incomplete or frozen one could fork).
    /// - Parameters:
    ///   - events: the ledger's events, as reduced into `state`; the intent's content is read from them.
    ///   - now: milliseconds since 1970.
    ///   - isMember: whether a user is a joined member of the ledger's room now; nil when unknown (then not rejected for it).
    public static func next(state: CoinLedgerState, events: [CoinEvent], me: CoinCoordinator, now: Int64,
                            isMember: (UserID) -> Bool? = { _ in nil }) -> CoinWire.Entry? {
        guard state.coordinator == me, state.status == .complete, let intentID = state.pendingIntents.first,
              let event = events.first(where: { $0.eventID == intentID }), case .content(let value) = event.payload,
              let intent = CoinWire.intent(value, sender: event.sender, ledger: state.ledgerID)
        else { return nil }
        return entry(state, decide(intentID, intent, sender: event.sender, state: state, now: now, isMember: isMember))
    }

    /// An entry on top of the head; authority changes start the next epoch (PROTOCOL §6).
    public static func entry(_ state: CoinLedgerState, _ operation: CoinWire.Operation) -> CoinWire.Entry {
        let epoch: Int64
        switch operation {
        case .authority, .takeover: epoch = state.epoch + 1
        default: epoch = state.epoch
        }
        return CoinWire.Entry(seq: state.head.seq + 1, prev: state.head.hash, epoch: epoch, operation: operation)
    }

    static func decide(_ id: EventID, _ intent: CoinWire.Intent, sender: UserID, state: CoinLedgerState, now: Int64,
                       isMember: (UserID) -> Bool?) -> CoinWire.Operation {
        if let expiresAt = intent.expiresAt, now + expiryMargin > expiresAt { return .reject(intent: id, reason: .expired) }
        // Coins sent to someone who left would be stranded (Q-COIN-LEAVE, D190).
        if case .transfer(let to) = intent.action, isMember(to) == false { return .reject(intent: id, reason: .notMember) }
        guard state.balance(of: CoinAccount(sender)) >= intent.amount else { return .reject(intent: id, reason: .insufficientBalance) }
        switch intent.action {
        case .transfer(let to):
            let (sum, overflow) = state.balance(of: CoinAccount(to)).addingReportingOverflow(intent.amount)
            guard !overflow, sum <= CoinProtocol.maximumAmount else { return .reject(intent: id, reason: .invalid) }
            return .transfer(intent: id, from: sender, to: to, amount: intent.amount)
        case .burn:
            return .burn(intent: id, from: sender, amount: intent.amount)
        }
    }
}
