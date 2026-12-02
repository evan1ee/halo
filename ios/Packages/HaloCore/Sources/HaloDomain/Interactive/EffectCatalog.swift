import Foundation
import HaloFoundation

/// The name of a celebration effect on the wire (`express.effect` root `effect`, docs/interactive-message/PROTOCOL.md §7).
/// Open-ended: a name this client doesn't know still decodes as a string, and `EffectModule.decode` then turns the root into
/// its fallback text, so a newer Halo can add effects without breaking older ones (Halo Effects Engine, D158).
public struct EffectID: RawRepresentable, Hashable, Sendable, Codable, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public init(from decoder: any Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { rawValue }

    // The first four (M23-4/M23-5, D157) keep their names and their shows.
    public static let heart = EffectID("heart")
    public static let celebration = EffectID("celebration")
    public static let fireworks = EffectID("fireworks")
    public static let firecrackers = EffectID("firecrackers")
    // Added with the engine (D158).
    public static let heartRain = EffectID("heart_rain")
    public static let hug = EffectID("hug")
    public static let starShower = EffectID("star_shower")
    public static let cherryBlossom = EffectID("cherry_blossom")
    public static let balloons = EffectID("balloons")
    public static let snow = EffectID("snow")
    public static let sparkles = EffectID("sparkles")
}

/// Where the effect plays: over the whole timeline, or inside its own card.
public enum EffectPresentation: String, Sendable, Equatable {
    case fullScreen
    case inline
}

/// How the effect picker groups effects.
public enum EffectCategory: String, Sendable, CaseIterable, Equatable {
    case celebrate, love, nature
}

/// How big the show is: more or fewer particles, a softer or fuller sound. On the wire as the root's optional `intensity`
/// (1, 2 or 3; absent means normal, so a normal effect's payload is the same as before D158).
public enum EffectIntensity: Int, Sendable, CaseIterable, Comparable, Codable {
    case subtle = 1
    case normal = 2
    case epic = 3

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Any number a newer client may send, clamped to the levels this client knows.
    public init(wire value: Int?) {
        guard let value else { self = .normal; return }
        self = Self(rawValue: min(max(value, Self.subtle.rawValue), Self.epic.rawValue)) ?? .normal
    }
}

/// What the protocol knows about one effect: its emoji and default sentence for the fallback text (English, D129), its group
/// in the picker, and where it plays. Its picture, sound and buzz live in `HaloDesignSystem.EffectRegistry` under the same ID.
public struct EffectDescriptor: Sendable, Equatable, Identifiable {
    public let id: EffectID
    public let emoji: String
    public let defaultSentence: String
    public let category: EffectCategory
    public let presentation: EffectPresentation
}

/// Every effect this client can send and play, in picker order (D158). Adding one: a descriptor here, a choreography in
/// `HaloDesignSystem/Components/Effects/Library` registered in `EffectRegistry`, and its name in FeatureTimeline.
public enum EffectCatalog {
    /// The four effects the More tab offers when there are no favourites (and the effects every Halo since M23 knows).
    public static let classics: [EffectID] = [.heart, .celebration, .fireworks, .firecrackers]

    public static let all: [EffectDescriptor] = [
        .init(id: .fireworks, emoji: "🎆", defaultSentence: "sent fireworks", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .firecrackers, emoji: "🧨", defaultSentence: "set off firecrackers", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .celebration, emoji: "🎉", defaultSentence: "is celebrating", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .balloons, emoji: "🎈", defaultSentence: "sent balloons", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .sparkles, emoji: "✨", defaultSentence: "sent sparkles", category: .celebrate, presentation: .inline),  // l10n:exempt: message body sent to other clients
        .init(id: .heart, emoji: "❤️", defaultSentence: "sent love", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .heartRain, emoji: "💕", defaultSentence: "sent a rain of hearts", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .hug, emoji: "🤗", defaultSentence: "sent a hug", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .starShower, emoji: "🌠", defaultSentence: "sent a star shower", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .cherryBlossom, emoji: "🌸", defaultSentence: "sent cherry blossoms", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .snow, emoji: "❄️", defaultSentence: "made it snow", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func descriptor(_ id: EffectID) -> EffectDescriptor? { byID[id] }

    public static func effects(in category: EffectCategory) -> [EffectDescriptor] { all.filter { $0.category == category } }
}

/// One effect to play, worked out from a root and its event: everything every client needs to give the same show (D157,
/// D158). The `id` is the event's, so a show is never queued twice.
public struct EffectRequest: Sendable, Equatable, Identifiable {
    public let id: EventID
    public let effect: EffectID
    public let seed: UInt64
    public let intensity: EffectIntensity
    public let presentation: EffectPresentation

    public init(id: EventID, effect: EffectID, seed: UInt64, intensity: EffectIntensity, presentation: EffectPresentation) {
        self.id = id
        self.effect = effect
        self.seed = seed
        self.intensity = intensity
        self.presentation = presentation
    }
}

/// Root + event → the show to play (D158): the catalog entry, the shared seed (`EffectModule.seed(of:eventID:)`) and the
/// clamped intensity. `nil` for an effect this client doesn't know (its card shows the fallback text instead).
public enum EffectResolver {
    public static func resolve(_ root: EffectModule.Root, eventID: EventID) -> EffectRequest? {
        guard let descriptor = EffectCatalog.descriptor(root.effect) else { return nil }
        return EffectRequest(id: eventID, effect: descriptor.id, seed: EffectModule.seed(of: root, eventID: eventID),
                             intensity: EffectIntensity(wire: root.intensity), presentation: descriptor.presentation)
    }
}
