import Foundation
import HaloFoundation

/// `manage.coin`: the card of a Halo Coin transfer notice. The coordinator sends it after
/// a transfer it settled is on the verified chain; it is an IMP root (`m.text` with a mention, no relation) and only a
/// notification. HCP never reads it: balances, validity and history come from the Coin events alone. A reader shows it as
/// settled only after finding the same transfer in its own verified copy of the ledger (`verify`).
public enum CoinTransferModule {
    public static let kind = InteractiveKind.coinTransfer
    public static let version = 1

    /// The card's data: which chain entry it is about and what it claims that entry did. Copied from the verified entry.
    public struct Notice: Codable, Sendable, Equatable {
        /// The ledger's genesis event ID.
        public let ledger: String
        /// The settlement's chain position: its `seq` and entry hash.
        public let seq: Int64
        public let hash: String
        public let from: String
        public let to: String
        /// In the currency's smallest unit.
        public let amount: Int64
        public let code: String
        public let decimals: Int

        public init(ledger: EventID, seq: Int64, hash: String, from: UserID, to: UserID, amount: Int64, code: String, decimals: Int) {
            self.ledger = ledger.rawValue
            self.seq = seq
            self.hash = hash
            self.from = from.rawValue
            self.to = to.rawValue
            self.amount = amount
            self.code = code
            self.decimals = decimals
        }

        public var ledgerID: EventID? { try? EventID(ledger) }
        public var sender: UserID? { try? UserID(from) }
        public var recipient: UserID? { try? UserID(to) }
    }

    /// What a reader may say about a notice, from its own verified ledger only.
    public enum Status: Sendable, Equatable {
        /// The ledger has this entry, written by the notice's sender, with the same transfer.
        case settled
        /// This device hasn't read the ledger up to that entry yet (or doesn't have the ledger): nothing is claimed.
        case checking
        /// The ledger can't be read in full here (incomplete or declared only): the notice can't be checked.
        case unverifiable
        /// The ledger says something else at that position, or someone other than its writer sent the notice.
        case mismatch
    }

    /// The notice in a root, or nil when its data breaks the schema (the fallback text shows instead).
    public static func decode(_ envelope: InteractiveEnvelope) -> Notice? {
        guard envelope.kind == kind, envelope.version == version, envelope.role == .root,
              let notice = InteractiveCodec.data(Notice.self, from: envelope), isValid(notice) else { return nil }
        return notice
    }

    public static func isValid(_ notice: Notice) -> Bool {
        notice.ledgerID != nil && notice.sender != nil && notice.recipient != nil && notice.from != notice.to
            && notice.seq >= 1 && (1...CoinProtocol.maximumAmount).contains(notice.amount)
            && notice.hash.count == 64 && notice.hash.allSatisfy { $0.isHexDigit && !$0.isUppercase }
            && (1...12).contains(notice.code.count) && notice.code.allSatisfy { ("A"..."Z").contains($0) || ("0"..."9").contains($0) }
            && (0...6).contains(notice.decimals)
    }

    /// The notice for an applied entry of `state`, or nil unless it is a transfer on the verified chain. Built from the entry
    /// alone, never from an intent.
    public static func notice(for entry: CoinAppliedEntry, in state: CoinLedgerState) -> Notice? {
        guard case .transfer(_, let from, let to, let amount)? = entry.operation,
              state.history.contains(entry) else { return nil }
        return Notice(ledger: state.ledgerID, seq: entry.position.seq, hash: entry.position.hash, from: from, to: to, amount: amount,
                      code: state.currency.code, decimals: state.currency.decimals)
    }

    /// Checks a notice sent by `sender` against this device's reduced ledger (nil: not known here). Pure.
    public static func verify(_ notice: Notice, sender: UserID, ledger state: CoinLedgerState?) -> Status {
        guard let state, state.ledgerID.rawValue == notice.ledger else { return .checking }
        if let entry = state.history.first(where: { $0.position.seq == notice.seq }) {
            guard entry.position.hash == notice.hash, entry.sender == sender,
                  case .transfer(_, let from, let to, let amount)? = entry.operation,
                  from.rawValue == notice.from, to.rawValue == notice.to, amount == notice.amount,
                  state.currency.code == notice.code, state.currency.decimals == notice.decimals else { return .mismatch }
            return .settled
        }
        switch state.status {
        case .incomplete, .declaredUnreadable: return .unverifiable
        // A frozen or degraded chain stopped before that entry; a newer head without it means another entry holds the position.
        case .complete, .rebuilding, .degraded, .frozen: return notice.seq <= state.head.seq ? .mismatch : .checking
        }
    }

    /// What other clients show (English).
    public static func fallback(_ notice: Notice) -> String {
        "🪙 \(notice.from) sent \(notice.to) \(CoinNotice.format(notice.amount, decimals: notice.decimals)) \(notice.code)"  // l10n:exempt: message body sent to other clients
    }

    /// The transfer a `fallback` line states, for places that have only the message's text (the chat list). It is what the
    /// message says, not a checked claim.
    public static func stated(in text: String) -> (from: UserID, to: UserID, amount: String)? {
        let words = text.split(separator: " ", omittingEmptySubsequences: false)
        guard words.count == 6, words[0] == "🪙", words[2] == "sent",
              let from = try? UserID(String(words[1])), let to = try? UserID(String(words[3])),
              words[4].allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }), !words[4].isEmpty else { return nil }
        return (from, to, "\(words[4]) \(words[5])")
    }
}
