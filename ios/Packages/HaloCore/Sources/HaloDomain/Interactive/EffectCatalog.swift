import Foundation
import HaloFoundation

/// The name of a celebration effect on the wire (`express.effect` root `effect`).
/// Open-ended: a name this client doesn't know still decodes as a string, and `EffectModule.decode` then turns the root into
/// its fallback text, so a newer Halo can add effects without breaking older ones.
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

    // Halo Emoji v1.0 Schema 5 official catalogue IDs (`evan1ee/halo-emoji` `spec/catalogue/v1.json`).
    public static let fireworkBurst = EffectID("firework_burst")
    public static let celebrationBurst = EffectID("celebration_burst")
    public static let firecrackerBurst = EffectID("firecracker_burst")
    public static let redEnvelopeRain = EffectID("red_envelope_rain")
    public static let victoryBurst = EffectID("victory_burst")
    public static let heartExplosion = EffectID("heart_explosion")
    public static let kissBurst = EffectID("kiss_burst")
    public static let warmHug = EffectID("warm_hug")
    public static let heartbreak = EffectID("heartbreak")
    public static let loveSupport = EffectID("love_support")
    public static let laughExplosion = EffectID("laugh_explosion")
    public static let cryingRain = EffectID("crying_rain")
    public static let rageBurst = EffectID("rage_burst")
    public static let mindBlown = EffectID("mind_blown")
    public static let gratitudeBurst = EffectID("gratitude_burst")
    public static let bombExplosion = EffectID("bomb_explosion")
    public static let emojiFight = EffectID("emoji_fight")
    public static let lightningStrike = EffectID("lightning_strike")
    public static let infernoBurst = EffectID("inferno_burst")
    public static let tidalWave = EffectID("tidal_wave")
    public static let fireAndIceFight = EffectID("fire_and_ice_fight")
    public static let tornadoChaos = EffectID("tornado_chaos")
    public static let meteorImpact = EffectID("meteor_impact")
    public static let energyShield = EffectID("energy_shield")
    public static let frostExplosion = EffectID("frost_explosion")
    public static let rocketLaunch = EffectID("rocket_launch")
    public static let royalCrown = EffectID("royal_crown")
    public static let moneyRain = EffectID("money_rain")
    public static let diamondGlory = EffectID("diamond_glory")
    public static let roseGift = EffectID("rose_gift")
    public static let surpriseParty = EffectID("surprise_party")
    public static let wiltingRose = EffectID("wilting_rose")
    public static let hatTrick = EffectID("hat_trick")
    public static let discoDancer = EffectID("disco_dancer")
}

/// Where the effect plays: over the whole timeline, or inside its own card.
public enum EffectPresentation: String, Sendable, Equatable {
    case fullScreen
    case inline
}

/// How Express groups effects (picker order; local only, never on the wire).
public enum EffectCategory: String, Sendable, CaseIterable, Equatable {
    case celebrate, love, fun, mood, nature, magic, support
}

/// A curated set of effects for an occasion: only IDs of registered effects, so a collection never needs its
/// own show. Local only, never on the wire.
public struct EffectCollection: Sendable, Equatable, Identifiable {
    public let id: String
    public let emoji: String
    public let effects: [EffectID]
}

/// How big the show is: more or fewer particles, a softer or fuller sound. On the wire as the root's optional `intensity`
/// (1, 2 or 3; absent means normal, so a normal effect's payload stays compatible with older clients).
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

/// What the protocol knows about one effect: its emoji and default sentence for the fallback text (English), its group
/// in the picker, and where it plays. Its picture, sound and buzz live in Halo FX (`evan1ee/halo-emoji`) under the same ID.
public struct EffectDescriptor: Sendable, Equatable, Identifiable {
    public let id: EffectID
    public let emoji: String
    public let defaultSentence: String
    public let category: EffectCategory
    public let presentation: EffectPresentation
}

/// Every effect this client can send and play, in official Halo Emoji v1.0 (`spec/catalogue/v1.json`) order (ADR-0034).
public enum EffectCatalog {
    /// The four default effects the More tab offers when there are no favourites.
    public static let classics: [EffectID] = [.heartExplosion, .celebrationBurst, .fireworkBurst, .firecrackerBurst]

    public static let all: [EffectDescriptor] = [
        .init(id: .fireworkBurst, emoji: "🎆", defaultSentence: "sent a fireworks show", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .celebrationBurst, emoji: "🎉", defaultSentence: "started the party", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .firecrackerBurst, emoji: "🧨", defaultSentence: "set off a string of firecrackers", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .redEnvelopeRain, emoji: "🧧", defaultSentence: "sent a rain of red envelopes", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .victoryBurst, emoji: "🏆", defaultSentence: "is celebrating a victory", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .heartExplosion, emoji: "❤️", defaultSentence: "sent an explosion of love", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .kissBurst, emoji: "😘", defaultSentence: "sent a kiss", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .warmHug, emoji: "🤗", defaultSentence: "sent a warm hug", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .heartbreak, emoji: "💔", defaultSentence: "is heartbroken", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .loveSupport, emoji: "🫶", defaultSentence: "sent love and support", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .laughExplosion, emoji: "😂", defaultSentence: "is laughing out loud", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .cryingRain, emoji: "😭", defaultSentence: "is in tears", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .rageBurst, emoji: "😡", defaultSentence: "is furious", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .mindBlown, emoji: "🤯", defaultSentence: "is mind-blown", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .gratitudeBurst, emoji: "🙏", defaultSentence: "is grateful", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .bombExplosion, emoji: "💣", defaultSentence: "dropped a bomb", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .emojiFight, emoji: "🥊", defaultSentence: "started an Emoji Fight", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .lightningStrike, emoji: "⚡", defaultSentence: "called down lightning", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .infernoBurst, emoji: "🔥", defaultSentence: "set the chat on fire", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .tidalWave, emoji: "🏄", defaultSentence: "sent a tidal wave", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .fireAndIceFight, emoji: "⚔️", defaultSentence: "started a Fire vs Ice battle", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .tornadoChaos, emoji: "🌪️", defaultSentence: "unleashed a tornado", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .meteorImpact, emoji: "☄️", defaultSentence: "called down a meteor", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .energyShield, emoji: "⚛️", defaultSentence: "raised an energy shield", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .frostExplosion, emoji: "❄️", defaultSentence: "sent a blast of frost", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .rocketLaunch, emoji: "🚀", defaultSentence: "launched a rocket", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .royalCrown, emoji: "👑", defaultSentence: "crowned someone", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .moneyRain, emoji: "💸", defaultSentence: "made it rain money", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .diamondGlory, emoji: "💎", defaultSentence: "sent a diamond", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .roseGift, emoji: "🌹", defaultSentence: "sent a rose", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .surpriseParty, emoji: "🎊", defaultSentence: "threw a surprise party", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .wiltingRose, emoji: "🥀", defaultSentence: "sent a wilting rose", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .hatTrick, emoji: "🪄", defaultSentence: "pulled off a hat trick", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .discoDancer, emoji: "🕺", defaultSentence: "hit the disco floor", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func descriptor(_ id: EffectID) -> EffectDescriptor? { byID[id] }

    /// What the picker offers: the Halo Emoji v1.0 catalogue (evan1ee/halo-emoji `spec/catalogue/v1.json`), in its order.
    public static let offered: [EffectID] = all.map(\.id)
    private static let offeredSet = Set(offered)

    /// Whether the picker offers `id`.
    public static func isOffered(_ id: EffectID) -> Bool { offeredSet.contains(id) }

    /// The offered effects of one category, in `offered` order.
    public static func effects(in category: EffectCategory) -> [EffectDescriptor] {
        offered.compactMap(descriptor).filter { $0.category == category }
    }

    /// Express's showcase: the signature effects.
    public static let featured: [EffectID] = [.fireworkBurst, .heartExplosion, .warmHug, .laughExplosion, .lightningStrike, .tidalWave, .rocketLaunch, .diamondGlory]

    /// The collections the picker shows: each narrowed to offered effects, and only while that still leaves a choice of three.
    public static var offeredCollections: [EffectCollection] {
        collections.compactMap { collection in
            let effects = collection.effects.filter(isOffered)
            return effects.count >= 3 ? EffectCollection(id: collection.id, emoji: collection.emoji, effects: effects) : nil
        }
    }

    public static let collections: [EffectCollection] = []
}

/// One effect to play, worked out from a root and its event: everything every client needs to give the same show.
/// The `id` is the event's, so a show is never queued twice.
public struct EffectRequest: Sendable, Equatable, Identifiable {
    public let id: EventID
    public let effect: EffectID
    public let seed: UInt64
    /// The variation derivation to build the show with (halo-emoji ADR-0031): the message's own, 1 for older messages.
    public let variation: Int
    public let intensity: EffectIntensity
    public let presentation: EffectPresentation
    /// Optional sender message formed out of the effect's elements on screen (`nil` when no text was entered).
    public let message: String?
    /// Optional custom shared Halo Emoji Schema 5 recipe JSON (ADR-0013).
    public let recipe: String?

    public init(id: EventID, effect: EffectID, seed: UInt64, variation: Int = 1, intensity: EffectIntensity,
                presentation: EffectPresentation, message: String? = nil, recipe: String? = nil) {
        self.id = id
        self.effect = effect
        self.seed = seed
        self.variation = variation
        self.intensity = intensity
        self.presentation = presentation
        self.message = message
        self.recipe = recipe
    }
}

/// Root + event → the show to play: the catalog entry, the shared seed (`EffectModule.seed(of:eventID:)`) and the
/// clamped intensity. `nil` for an effect this client doesn't know (its card shows the fallback text instead).
public enum EffectResolver {
    public static func resolve(_ root: EffectModule.Root, eventID: EventID) -> EffectRequest? {
        let trimmed = root.text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let message = (trimmed?.isEmpty == false) ? trimmed : nil
        if let recipe = root.recipe, !recipe.isEmpty, recipe.utf8.count <= EffectModule.maximumRecipeBytes {
            return EffectRequest(id: eventID, effect: root.effect, seed: EffectModule.seed(of: root, eventID: eventID),
                                 variation: EffectModule.variation(of: root), intensity: EffectIntensity(wire: root.intensity), presentation: .fullScreen,
                                 message: message, recipe: recipe)
        }
        guard let descriptor = EffectCatalog.descriptor(root.effect) else { return nil }
        let presentation: EffectPresentation = message != nil ? .fullScreen : descriptor.presentation
        return EffectRequest(id: eventID, effect: descriptor.id, seed: EffectModule.seed(of: root, eventID: eventID),
                             variation: EffectModule.variation(of: root), intensity: EffectIntensity(wire: root.intensity), presentation: presentation, message: message)
    }
}
