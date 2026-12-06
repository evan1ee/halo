#if canImport(SwiftUI)
import Foundation
import HaloDomain

/// The built-in badge templates offered when creating a badge. Each suggests a name; the admin can rename it. No template is
/// rarer or worth more than another: a badge means what its room says it means.
public enum HaloBadgeCatalog {
    public struct Entry: Sendable, Identifiable, Hashable {
        public let template: HaloBadgeTemplate
        public let suggestedName: String
        public var id: String { "\(template.shape.rawValue)-\(template.material.rawValue)-\(template.symbol)" }
    }

    public static var entries: [Entry] {
        [
            entry(.medal, .gold, "moon.stars.fill", String(localized: "Night Owl", bundle: .module)),
            entry(.shield, .silver, "hands.sparkles.fill", String(localized: "Helping Hand", bundle: .module)),
            entry(.hexagon, .enamelSapphire, "bolt.fill", String(localized: "Spark", bundle: .module)),
            entry(.rosette, .enamelRuby, "heart.fill", String(localized: "Kindness", bundle: .module)),
            entry(.medal, .silver, "star.fill", String(localized: "Star", bundle: .module)),
            entry(.shield, .gold, "trophy.fill", String(localized: "Champion", bundle: .module)),
            entry(.medal, .enamelEmerald, "leaf.fill", String(localized: "Growth", bundle: .module)),
            entry(.rosette, .gold, "crown.fill", String(localized: "Founder", bundle: .module)),
            entry(.hexagon, .bronze, "flame.fill", String(localized: "On Fire", bundle: .module)),
            entry(.medal, .bronze, "book.closed.fill", String(localized: "Storyteller", bundle: .module)),
            entry(.hexagon, .gold, "lightbulb.fill", String(localized: "Bright Idea", bundle: .module)),
            entry(.medal, .roseGold, "music.note", String(localized: "Good Vibes", bundle: .module)),
            entry(.rosette, .enamelAmethyst, "paintbrush.pointed.fill", String(localized: "Creator", bundle: .module)),
            entry(.shield, .graphite, "mountain.2.fill", String(localized: "Summit", bundle: .module)),
            entry(.medal, .roseGold, "hand.wave.fill", String(localized: "Welcome", bundle: .module)),
            entry(.hexagon, .enamelAmethyst, "sparkles", String(localized: "Magic Moment", bundle: .module)),
        ]
    }

    /// Symbols offered in the editor besides the templates' own.
    public static let symbols = [
        "star.fill", "heart.fill", "bolt.fill", "flame.fill", "leaf.fill", "crown.fill", "trophy.fill", "moon.stars.fill", "sun.max.fill",
        "sparkles", "lightbulb.fill", "book.closed.fill", "music.note", "paintbrush.pointed.fill", "camera.fill", "gamecontroller.fill",
        "mountain.2.fill", "hands.sparkles.fill", "hand.wave.fill", "hand.thumbsup.fill", "person.2.fill", "globe.europe.africa.fill",
        "graduationcap.fill", "figure.run", "cup.and.saucer.fill", "fork.knife", "gift.fill", "rosette", "medal.fill", "checkmark.seal.fill",
    ]

    private static func entry(_ shape: HaloBadgeShape, _ material: HaloBadgeMaterial, _ symbol: String, _ name: String) -> Entry {
        Entry(template: HaloBadgeTemplate(shape: shape, material: material, symbol: symbol), suggestedName: name)
    }
}

/// VoiceOver text for a badge: what it is and who gave it, never just "image".
public enum HaloBadgeAccessibility {
    public static func label(name: String, template: HaloBadgeTemplate) -> String {
        String(localized: "\(name) badge, \(template.material.displayName) \(template.shape.displayName)", bundle: .module)
    }

    public static func label(name: String, template: HaloBadgeTemplate, awardedBy issuer: String, on date: Date) -> String {
        let day = date.formatted(date: .long, time: .omitted)
        return String(localized: "\(name) badge, \(template.material.displayName) \(template.shape.displayName), awarded by \(issuer) on \(day)",
                      bundle: .module)
    }
}
#endif
