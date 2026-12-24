import Foundation
import HaloDomain
import HaloFoundation

/// Amounts as people type and read them: the ledger keeps integers in the currency's smallest unit.
public enum CoinAmountText {
    /// `"12.5"` with 2 decimals → 1250. Nil for zero, a negative, too many decimals, or more than the protocol allows.
    public static func parse(_ text: String, decimals: Int) -> Int64? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let whole = parts.first, !whole.isEmpty || parts.count == 2,
              whole.allSatisfy(\.isASCIIDigit) else { return nil }
        let fraction = parts.count == 2 ? parts[1] : ""
        guard fraction.count <= decimals, fraction.allSatisfy(\.isASCIIDigit), parts.count == 1 || !fraction.isEmpty else { return nil }
        let digits = String(whole) + String(fraction) + String(repeating: "0", count: decimals - fraction.count)
        guard digits.count <= 16, let value = Int64(digits), value > 0, value <= CoinProtocol.maximumAmount else { return nil }
        return value
    }

    /// 1250 with 2 decimals → `"12.50"`.
    public static func format(_ amount: Int64, decimals: Int) -> String {
        guard decimals > 0 else { return String(amount) }
        let sign = amount < 0 ? "-" : "", magnitude = String(amount.magnitude)
        let padded = String(repeating: "0", count: max(0, decimals + 1 - magnitude.count)) + magnitude
        let split = padded.index(padded.endIndex, offsetBy: -decimals)
        return "\(sign)\(padded[..<split]).\(padded[split...])"
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}

/// The wallet's words for ledger states. Every status other than `complete` is shown.
enum CoinWalletText {
    static func status(_ status: CoinLedgerStatus) -> String {
        switch status {
        case .complete: String(localized: "Up to date", bundle: .module)
        case .rebuilding: String(localized: "Reading the ledger…", bundle: .module)
        case .incomplete, .declaredUnreadable: String(localized: "Some entries can't be read yet", bundle: .module)
        case .degraded: String(localized: "Some entries were deleted", bundle: .module)
        case .frozen: String(localized: "Stopped: the ledger split in two", bundle: .module)
        }
    }

    static func explanation(_ status: CoinLedgerStatus, unprovenOnly: Bool = false) -> String? {
        switch status {
        case .incomplete where unprovenOnly:
            String(localized: "The newest entry can't be trusted yet: the device that sent it isn't verified, or its sender's identity changed. No balance is shown until that is settled.", bundle: .module)
        case .complete, .rebuilding: nil
        case .incomplete:
            String(localized: "Entries sent while you weren't in this chat, or whose keys haven't arrived, can't be read. Balances may be out of date.", bundle: .module)
        case .declaredUnreadable: declaredExplanation
        case .degraded:
            String(localized: "Someone deleted entries of this ledger. Nothing new is settled until the issuer resolves it.", bundle: .module)
        case .frozen:
            String(localized: "Two different entries follow the same one. Nothing new is settled until the issuer picks one.", bundle: .module)
        }
    }

    /// A ledger declared in the room whose start this device can't decrypt.
    static var declaredExplanation: String {
        String(localized: "This device can't read how these points started, so no balance is shown and nothing can be sent.", bundle: .module)
    }

    /// Draft for legal review: shown under every wallet screen until the founder signs it off.
    static var noCashValue: String {
        String(localized: "Points have no cash value. They can't be bought, sold or exchanged for money, and Halo doesn't hold them for anyone.", bundle: .module)
    }
}
