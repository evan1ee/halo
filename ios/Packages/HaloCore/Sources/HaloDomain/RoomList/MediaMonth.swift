import Foundation

/// Media of one calendar month, in the order it was given (the galleries list the newest first).
public struct MediaMonth<Item: Sendable>: Sendable, Identifiable {
    /// `yyyy-MM`.
    public let id: String
    /// A moment in the month, for its title.
    public let date: Date
    public let items: [Item]

    /// Groups `items` by the calendar month of `date`, months in order of first appearance.
    public static func group(_ items: [Item], calendar: Calendar, date: (Item) -> Date) -> [MediaMonth] {
        var order: [String] = []
        var buckets: [String: (date: Date, items: [Item])] = [:]
        for item in items {
            let moment = date(item)
            let parts = calendar.dateComponents([.year, .month], from: moment)
            let key = String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
            if buckets[key] == nil {
                order.append(key)
                buckets[key] = (moment, [])
            }
            buckets[key]?.items.append(item)
        }
        return order.compactMap { key in buckets[key].map { MediaMonth(id: key, date: $0.date, items: $0.items) } }
    }
}
