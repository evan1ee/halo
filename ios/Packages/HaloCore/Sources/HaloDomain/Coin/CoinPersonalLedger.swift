import Foundation
import HaloFoundation

/// One person's view across room ledgers (docs/coin/PROTOCOL.md §9): a projection of `CoinLedgerState`s, never a ledger of its own.
/// Currencies never mix: each line is one ledger. Pure; works on Linux.
public enum CoinPersonalLedger {
    public struct Line: Sendable, Equatable {
        public let ledgerID: EventID
        public let room: RoomID
        public let currency: CoinCurrency
        public let balance: Int64
        public let pendingIntents: Int
        public let isIssuer: Bool
        public let status: CoinLedgerStatus
    }

    /// The ledgers in which `user` holds a balance, has a pending intent or is the issuer; by currency code, then ledger ID.
    /// `pendingSenders` maps a pending intent to its sender (the reducer returns the IDs; the projection knows who sent them).
    public static func lines(for user: UserID, in ledgers: [CoinLedgerState],
                             pendingSenders: [EventID: UserID] = [:]) -> [Line] {
        ledgers.compactMap { ledger -> Line? in
            let balance = ledger.balance(of: CoinAccount(user))
            let pending = ledger.pendingIntents.filter { pendingSenders[$0] == user }.count
            let isIssuer = ledger.issuer == user
            guard balance > 0 || pending > 0 || isIssuer else { return nil }
            return Line(ledgerID: ledger.ledgerID, room: ledger.room, currency: ledger.currency, balance: balance,
                        pendingIntents: pending, isIssuer: isIssuer, status: ledger.status)
        }
        .sorted { lhs, rhs in
            if lhs.currency.code != rhs.currency.code { return lhs.currency.code < rhs.currency.code }
            return Array(lhs.ledgerID.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.ledgerID.rawValue.utf8))
        }
    }
}
