import Foundation
import HaloFoundation

/// The notify message a coordinator sends after a transfer reaches the chain (D190, amended): an `m.text` that mentions the
/// recipient, so they get a push and every client shows its text, carrying the `manage.coin` card (`CoinTransferModule`). It has
/// no relation: a reference to the genesis would put a non-Coin event in the ledger's relations. A notification only: HCP never
/// reads it, and sending it can fail without touching the settlement.
public struct CoinNotice: Sendable, Equatable {
    public let body: String
    public let mention: UserID
    /// The card's data, copied from the verified entry.
    public let card: CoinTransferModule.Notice

    /// For a transfer on `state`'s verified chain; nil for any other entry.
    public static func after(_ entry: CoinAppliedEntry, in state: CoinLedgerState) -> CoinNotice? {
        guard let card = CoinTransferModule.notice(for: entry, in: state), let to = card.recipient else { return nil }
        return CoinNotice(body: CoinTransferModule.fallback(card), mention: to, card: card)
    }

    /// The raw `m.room.message` content: the fallback text, the mention and the interactive object.
    public var contentJSON: Data {
        let interactive: CanonicalJSON.Value = .object([
            "kind": .string(CoinTransferModule.kind.rawValue), "v": .integer(Int64(CoinTransferModule.version)),
            "data": .object([
                "ledger": .string(card.ledger), "seq": .integer(card.seq), "hash": .string(card.hash), "from": .string(card.from),
                "to": .string(card.to), "amount": .integer(card.amount), "code": .string(card.code),
                "decimals": .integer(Int64(card.decimals)),
            ]),
        ])
        return CanonicalJSON.encode(.object([
            "msgtype": .string("m.text"), "body": .string(body),
            "m.mentions": .object(["user_ids": .array([.string(mention.rawValue)])]),
            InteractiveCodec.contentKey: interactive,
        ]))
    }

    /// An amount in the currency's smallest unit, shown with its decimals (`1234`, 2 → `12.34`).
    public static func format(_ amount: Int64, decimals: Int) -> String {
        guard decimals > 0 else { return String(amount) }
        let digits = String(amount).leftPadded(to: decimals + 1)
        let split = digits.index(digits.endIndex, offsetBy: -decimals)
        return "\(digits[..<split]).\(digits[split...])"
    }
}

private extension String {
    func leftPadded(to length: Int) -> String { count >= length ? self : String(repeating: "0", count: length - count) + self }
}
