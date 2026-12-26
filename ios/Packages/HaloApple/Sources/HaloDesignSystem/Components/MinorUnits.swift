import Foundation

/// An amount counted in a currency's smallest unit, as text in that currency. `Decimal` only: never a floating-point amount.
public enum MinorUnits {
    /// The currency's minor-unit digits (EUR 2, JPY 0, BHD 3).
    public static func digits(_ currency: String) -> Int {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        return formatter.maximumFractionDigits
    }

    public static func decimal(_ minor: Int64, _ currency: String) -> Decimal {
        Decimal(minor) / pow(Decimal(10), digits(currency))
    }

    public static func format(_ minor: Int64, _ currency: String) -> String {
        decimal(minor, currency).formatted(.currency(code: currency))
    }
}
