import Foundation

/// The only emoji a status may be. Change `version` whenever the list changes; an emoji that was removed is no longer
/// drawn or accepted, whatever a profile still holds.
public enum StatusEmojiCatalog {
    public static let version = 1

    public enum Category: CaseIterable, Sendable {
        case mood, energy, work, activities, social, travel

        public var emoji: [String] {
            switch self {
            case .mood: ["😊", "😁", "🥰", "😍", "😎", "🤩", "😌", "🥳"]
            case .energy: ["😴", "🥱", "😮‍💨", "😔", "😢", "🤒", "💪", "🧘"]
            case .work: ["💻", "📚", "🎧", "✍️", "🧠", "📞", "🔬", "🛠️"]
            case .activities: ["🎮", "🏃", "🚴", "🏋️", "⚽", "🎨", "🎵", "📷"]
            case .social: ["👋", "🤝", "💬", "🚫", "🔕", "❤️", "🥂", "🎉"]
            case .travel: ["🏖️", "✈️", "🚗", "🏕️", "🌴", "🍽️", "☕", "🏠"]
            }
        }
    }

    private static let byBareForm = Dictionary(uniqueKeysWithValues: Category.allCases.flatMap(\.emoji).map { (bare($0), $0) })

    /// The catalog's spelling of `raw`, or `nil` when it isn't listed. Clients differ in whether they send the emoji
    /// presentation selector, so it is ignored in the comparison.
    public static func canonical(_ raw: String?) -> String? {
        raw.flatMap { byBareForm[bare($0)] }
    }

    private static func bare(_ emoji: String) -> String {
        String(String.UnicodeScalarView(emoji.unicodeScalars.filter { $0.value != 0xFE0F }))
    }
}

/// A status emoji and when it ends, as the `m.status` profile field (MSC4426) holds them: the emoji, and a `text`
/// another client can read.
public struct EmojiStatus: Sendable, Equatable {
    /// As the server has it, which another client may have written; draw `shownEmoji(at:)` instead.
    public let emoji: String
    /// `nil`: until it is changed or removed.
    public let expiresAt: Date?

    /// The text holds whole minutes, so an end is rounded up to one.
    public init(emoji: String, expiresAt: Date? = nil) {
        self.emoji = StatusEmojiCatalog.canonical(emoji) ?? emoji
        self.expiresAt = expiresAt.map { Date(timeIntervalSince1970: ($0.timeIntervalSince1970 / 60).rounded(.up) * 60) }
    }

    /// `nil` without an emoji. Text that isn't Halo's expiry, as another client may write, means no expiry.
    public init?(emoji: String?, statusText: String?) {
        guard let emoji, !emoji.isEmpty else { return nil }
        let formatter = Self.formatter()
        let end = statusText.flatMap { text in formatter.date(from: text).flatMap { formatter.string(from: $0) == text ? $0 : nil } }
        self.init(emoji: emoji, expiresAt: end)
    }

    public var statusText: String { expiresAt.map { Self.formatter().string(from: $0) } ?? "" }

    public func isExpired(at time: Date) -> Bool { expiresAt.map { $0 <= time } ?? false }

    /// What to draw: `nil` once ended, or for an emoji that isn't in the catalog.
    public func shownEmoji(at time: Date) -> String? {
        isExpired(at: time) ? nil : StatusEmojiCatalog.canonical(emoji)
    }

    /// A protocol value every client reads the same way, so never localised.
    private static func formatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "'Until 'yyyy-MM-dd HH:mm' UTC'"  // l10n:exempt: protocol value in the status text
        return formatter
    }
}
