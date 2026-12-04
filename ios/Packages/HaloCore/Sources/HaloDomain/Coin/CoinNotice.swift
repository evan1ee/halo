import Foundation
import HaloFoundation

/// The notify message a coordinator sends after a transfer reaches the chain (D190, Q-COIN-NOTIFY): a plain `m.text` that
/// mentions the recipient, so they get a push and every client shows it. It carries no relation: a reference to the genesis
/// would put a non-Coin event in the ledger's relations.
public struct CoinNotice: Sendable, Equatable {
    public let body: String
    public let mention: UserID

    /// For a settled `transfer`; nil for any other operation.
    public static func after(_ operation: CoinWire.Operation, currency: CoinCurrency) -> CoinNotice? {
        guard case .transfer(_, let from, let to, let amount) = operation else { return nil }
        let text = "🪙 \(from.rawValue) sent \(to.rawValue) \(format(amount, decimals: currency.decimals)) \(currency.code)"  // l10n:exempt: message body sent to other clients
        return CoinNotice(body: text, mention: to)
    }

    /// The raw `m.room.message` content.
    public var contentJSON: Data {
        CanonicalJSON.encode(.object([
            "msgtype": .string("m.text"), "body": .string(body),
            "m.mentions": .object(["user_ids": .array([.string(mention.rawValue)])]),
        ]))
    }

    /// An amount in the currency's smallest unit, shown with its decimals (`1234`, 2 → `12.34`).
    static func format(_ amount: Int64, decimals: Int) -> String {
        guard decimals > 0 else { return String(amount) }
        let digits = String(amount).leftPadded(to: decimals + 1)
        let split = digits.index(digits.endIndex, offsetBy: -decimals)
        return "\(digits[..<split]).\(digits[split...])"
    }
}

private extension String {
    func leftPadded(to length: Int) -> String { count >= length ? self : String(repeating: "0", count: length - count) + self }
}
