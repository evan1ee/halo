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
    // Added with Express (D159).
    public static let champagne = EffectID("champagne")
    public static let goldenRain = EffectID("golden_rain")
    public static let victory = EffectID("victory")
    public static let heartbeat = EffectID("heartbeat")
    public static let rosePetals = EffectID("rose_petals")
    public static let loveBubbles = EffectID("love_bubbles")
    public static let lol = EffectID("lol")
    public static let boom = EffectID("boom")
    public static let slap = EffectID("slap")
    public static let sunshine = EffectID("sunshine")
    public static let rain = EffectID("rain")
    public static let goodNight = EffectID("good_night")
    public static let firedUp = EffectID("fired_up")
    public static let mindBlown = EffectID("mind_blown")
    public static let autumnLeaves = EffectID("autumn_leaves")
    public static let butterflies = EffectID("butterflies")
    public static let fireflies = EffectID("fireflies")
    public static let lightning = EffectID("lightning")
    public static let aurora = EffectID("aurora")
    public static let highFive = EffectID("high_five")
    public static let thankYou = EffectID("thank_you")
    public static let youGotThis = EffectID("you_got_this")
    // Expanded Express pack (30 effects across all 7 categories).
    public static let birthdayCake = EffectID("birthday_cake")
    public static let skyLanterns = EffectID("sky_lanterns")
    public static let redEnvelopes = EffectID("red_envelopes")
    public static let discoBall = EffectID("disco_ball")
    public static let flyingKisses = EffectID("flying_kisses")
    public static let loveLetter = EffectID("love_letter")
    public static let ringSparkle = EffectID("ring_sparkle")
    public static let ghostBoo = EffectID("ghost_boo")
    public static let popcornPop = EffectID("popcorn_pop")
    public static let makeItRain = EffectID("make_it_rain")
    public static let sillyHonk = EffectID("silly_honk")
    public static let freeze = EffectID("freeze")
    public static let windGust = EffectID("wind_gust")
    public static let rainbow = EffectID("rainbow")
    public static let cozySteam = EffectID("cozy_steam")
    public static let sleepyZzz = EffectID("sleepy_zzz")
    public static let steamPuff = EffectID("steam_puff")
    public static let oceanWave = EffectID("ocean_wave")
    public static let dandelionWishes = EffectID("dandelion_wishes")
    public static let luckyClovers = EffectID("lucky_clovers")
    public static let spookyBats = EffectID("spooky_bats")
    public static let holidayLights = EffectID("holiday_lights")
    public static let crystalAura = EffectID("crystal_aura")
    public static let magicWand = EffectID("magic_wand")
    public static let ufoBeam = EffectID("ufo_beam")
    public static let comet = EffectID("comet")
    public static let standingOvation = EffectID("standing_ovation")
    public static let flowerBouquet = EffectID("flower_bouquet")
    public static let getWellSoon = EffectID("get_well_soon")
    public static let graduationCaps = EffectID("graduation_caps")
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

/// A curated set of effects for an occasion (Express, D159): only IDs of registered effects, so a collection never needs its
/// own show. Local only, never on the wire.
public struct EffectCollection: Sendable, Equatable, Identifiable {
    public let id: String
    public let emoji: String
    public let effects: [EffectID]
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
        .init(id: .hug, emoji: "🤗", defaultSentence: "sent a hug", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .starShower, emoji: "🌠", defaultSentence: "sent a star shower", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .cherryBlossom, emoji: "🌸", defaultSentence: "sent cherry blossoms", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .snow, emoji: "❄️", defaultSentence: "made it snow", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .champagne, emoji: "🍾", defaultSentence: "popped the champagne", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .goldenRain, emoji: "🪙", defaultSentence: "made it rain gold", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .victory, emoji: "🏆", defaultSentence: "is celebrating a win", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .heartbeat, emoji: "💓", defaultSentence: "sent a heartbeat", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .rosePetals, emoji: "🌹", defaultSentence: "sent rose petals", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .loveBubbles, emoji: "🫧", defaultSentence: "sent love bubbles", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .lol, emoji: "😂", defaultSentence: "is laughing out loud", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .boom, emoji: "💥", defaultSentence: "went BOOM", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .slap, emoji: "🖐️", defaultSentence: "sent a cartoon slap", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .sunshine, emoji: "☀️", defaultSentence: "sent some sunshine", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .rain, emoji: "🌧️", defaultSentence: "is in a rainy mood", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .goodNight, emoji: "🌙", defaultSentence: "said good night", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .firedUp, emoji: "🔥", defaultSentence: "is fired up", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .mindBlown, emoji: "🤯", defaultSentence: "is mind-blown", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .autumnLeaves, emoji: "🍂", defaultSentence: "sent autumn leaves", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .butterflies, emoji: "🦋", defaultSentence: "sent butterflies", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .fireflies, emoji: "🌟", defaultSentence: "sent fireflies", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .lightning, emoji: "⚡", defaultSentence: "sent lightning", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .aurora, emoji: "🌌", defaultSentence: "sent the northern lights", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .highFive, emoji: "🙌", defaultSentence: "sent a high five", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .thankYou, emoji: "🙏", defaultSentence: "says thank you", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .youGotThis, emoji: "💪", defaultSentence: "says you've got this", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Celebrate additions
        .init(id: .birthdayCake, emoji: "🎂", defaultSentence: "sent a birthday cake", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .skyLanterns, emoji: "🏮", defaultSentence: "released sky lanterns", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .redEnvelopes, emoji: "🧧", defaultSentence: "sent lucky red envelopes", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .discoBall, emoji: "🪩", defaultSentence: "started a disco party", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Love & Romance additions
        .init(id: .flyingKisses, emoji: "💋", defaultSentence: "sent flying kisses", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .loveLetter, emoji: "💌", defaultSentence: "sent a love letter", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .ringSparkle, emoji: "💍", defaultSentence: "sent a sparkling ring", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Fun additions
        .init(id: .ghostBoo, emoji: "👻", defaultSentence: "said boo!", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .popcornPop, emoji: "🍿", defaultSentence: "popped some popcorn", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .makeItRain, emoji: "💸", defaultSentence: "made it rain cash", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .sillyHonk, emoji: "🤡", defaultSentence: "sent a silly surprise", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .freeze, emoji: "🧊", defaultSentence: "froze the chat", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .windGust, emoji: "💨", defaultSentence: "blew a gust of wind", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Mood additions
        .init(id: .rainbow, emoji: "🌈", defaultSentence: "sent a rainbow", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .cozySteam, emoji: "☕️", defaultSentence: "sent a warm cup of coffee", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .sleepyZzz, emoji: "😴", defaultSentence: "is feeling sleepy", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .steamPuff, emoji: "😤", defaultSentence: "is letting off steam", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Nature & Seasons additions
        .init(id: .oceanWave, emoji: "🌊", defaultSentence: "sent an ocean wave", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .dandelionWishes, emoji: "🌻", defaultSentence: "sent dandelion wishes", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .luckyClovers, emoji: "🍀", defaultSentence: "sent lucky clovers", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .spookyBats, emoji: "🎃", defaultSentence: "sent spooky bats", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .holidayLights, emoji: "🎄", defaultSentence: "lit up holiday lights", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Magic additions
        .init(id: .crystalAura, emoji: "🔮", defaultSentence: "sent a crystal aura", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .magicWand, emoji: "🪄", defaultSentence: "waved a magic wand", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .ufoBeam, emoji: "🛸", defaultSentence: "beamed a UFO overhead", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .comet, emoji: "☄️", defaultSentence: "sent a blazing comet", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Support additions
        .init(id: .standingOvation, emoji: "👏", defaultSentence: "is giving a standing ovation", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .flowerBouquet, emoji: "💐", defaultSentence: "sent a flower bouquet", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .getWellSoon, emoji: "🩹", defaultSentence: "wishes you well soon", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .graduationCaps, emoji: "🎓", defaultSentence: "tossed graduation caps", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func descriptor(_ id: EffectID) -> EffectDescriptor? { byID[id] }

    public static func effects(in category: EffectCategory) -> [EffectDescriptor] { all.filter { $0.category == category } }

    /// Express's showcase: the signature effects (D159).
    public static let featured: [EffectID] = [.hug, .heartbeat, .starShower, .lightning, .cherryBlossom, .champagne, .aurora, .highFive]

    /// Effects for occasions (D159), in Express order.
    public static let collections: [EffectCollection] = [
        .init(id: "birthday", emoji: "🎂", effects: [.birthdayCake, .balloons, .celebration, .champagne, .fireworks, .discoBall]),
        .init(id: "congratulations", emoji: "🏆", effects: [.victory, .graduationCaps, .standingOvation, .champagne, .goldenRain, .youGotThis]),
        .init(id: "romance", emoji: "💘", effects: [.flyingKisses, .loveLetter, .ringSparkle, .heartbeat, .rosePetals, .heartRain]),
        .init(id: "friendship", emoji: "🤝", effects: [.hug, .highFive, .flowerBouquet, .popcornPop, .lol, .thankYou]),
        .init(id: "good_morning", emoji: "🌅", effects: [.cozySteam, .sunshine, .rainbow, .butterflies, .cherryBlossom]),
        .init(id: "good_night", emoji: "🌙", effects: [.sleepyZzz, .goodNight, .skyLanterns, .fireflies, .starShower, .aurora]),
        .init(id: "new_year", emoji: "🧧", effects: [.redEnvelopes, .skyLanterns, .firecrackers, .fireworks, .goldenRain, .champagne]),
        .init(id: "winter", emoji: "🎄", effects: [.holidayLights, .snow, .freeze, .starShower, .goldenRain, .sparkles]),
        .init(id: "valentines", emoji: "💝", effects: [.loveLetter, .flyingKisses, .heartRain, .rosePetals, .heartbeat, .hug]),
    ]
}

/// One effect to play, worked out from a root and its event: everything every client needs to give the same show (D157,
/// D158). The `id` is the event's, so a show is never queued twice.
public struct EffectRequest: Sendable, Equatable, Identifiable {
    public let id: EventID
    public let effect: EffectID
    public let seed: UInt64
    public let intensity: EffectIntensity
    public let presentation: EffectPresentation
    /// Optional sender message formed out of the effect's elements on screen (`nil` when no text was entered).
    public let message: String?

    public init(id: EventID, effect: EffectID, seed: UInt64, intensity: EffectIntensity, presentation: EffectPresentation,
                message: String? = nil) {
        self.id = id
        self.effect = effect
        self.seed = seed
        self.intensity = intensity
        self.presentation = presentation
        self.message = message
    }
}

/// Root + event → the show to play (D158): the catalog entry, the shared seed (`EffectModule.seed(of:eventID:)`) and the
/// clamped intensity. `nil` for an effect this client doesn't know (its card shows the fallback text instead).
public enum EffectResolver {
    public static func resolve(_ root: EffectModule.Root, eventID: EventID) -> EffectRequest? {
        guard let descriptor = EffectCatalog.descriptor(root.effect) else { return nil }
        let trimmed = root.text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let message = (trimmed?.isEmpty == false) ? trimmed : nil
        // Any effect carrying a message plays full-screen so the formed text has room to read; without a message, the
        // catalog's original presentation (including inline sparkles) is untouched.
        let presentation: EffectPresentation = message != nil ? .fullScreen : descriptor.presentation
        return EffectRequest(id: eventID, effect: descriptor.id, seed: EffectModule.seed(of: root, eventID: eventID),
                             intensity: EffectIntensity(wire: root.intensity), presentation: presentation, message: message)
    }
}
