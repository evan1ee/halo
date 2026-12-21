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

    // Halo Emoji v1.0 Schema 5 official catalogue IDs.
    public static let fireAndIceFight = EffectID("fire_and_ice_fight")
    public static let emojiFight = EffectID("emoji_fight")
    // The original four effects keep their names and their shows.
    public static let heart = EffectID("heart")
    public static let celebration = EffectID("celebration")
    public static let fireworks = EffectID("fireworks")
    public static let firecrackers = EffectID("firecrackers")
    // Engine effects.
    public static let heartRain = EffectID("heart_rain")
    public static let hug = EffectID("hug")
    public static let starShower = EffectID("star_shower")
    public static let cherryBlossom = EffectID("cherry_blossom")
    public static let balloons = EffectID("balloons")
    public static let snow = EffectID("snow")
    public static let sparkles = EffectID("sparkles")
    // Express effects.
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
    // Expanded Express pack 2 (28 effects across all 7 categories).
    public static let cheers = EffectID("cheers")
    public static let pinata = EffectID("pinata")
    public static let diwaliLamps = EffectID("diwali_lamps")
    public static let fullMoon = EffectID("full_moon")
    public static let cupidArrow = EffectID("cupid_arrow")
    public static let blush = EffectID("blush")
    public static let redThread = EffectID("red_thread")
    public static let slowDance = EffectID("slow_dance")
    public static let micDrop = EffectID("mic_drop")
    public static let chefsKiss = EffectID("chefs_kiss")
    public static let ninjaVanish = EffectID("ninja_vanish")
    public static let redAlert = EffectID("red_alert")
    public static let musicVibe = EffectID("music_vibe")
    public static let zenLotus = EffectID("zen_lotus")
    public static let recharge = EffectID("recharge")
    public static let sunsetGlow = EffectID("sunset_glow")
    public static let jellyfish = EffectID("jellyfish")
    public static let tropicalBloom = EffectID("tropical_bloom")
    public static let springSprout = EffectID("spring_sprout")
    public static let volcano = EffectID("volcano")
    public static let portal = EffectID("portal")
    public static let phoenix = EffectID("phoenix")
    public static let timeWarp = EffectID("time_warp")
    public static let glitchRain = EffectID("glitch_rain")
    public static let fistBump = EffectID("fist_bump")
    public static let rocketLaunch = EffectID("rocket_launch")
    public static let warmBowl = EffectID("warm_bowl")
    public static let goldStar = EffectID("gold_star")
    // Expanded Express pack 3 (28 effects across all 7 categories).
    public static let weddingBells = EffectID("wedding_bells")
    public static let ribbonCut = EffectID("ribbon_cut")
    public static let pizzaParty = EffectID("pizza_party")
    public static let crownRoyalty = EffectID("crown_royalty")
    public static let loveLock = EffectID("love_lock")
    public static let cuddleBear = EffectID("cuddle_bear")
    public static let starryKiss = EffectID("starry_kiss")
    public static let foreverInfinity = EffectID("forever_infinity")
    public static let drumroll = EffectID("drumroll")
    public static let levelUp = EffectID("level_up")
    public static let facepalm = EffectID("facepalm")
    public static let duckParade = EffectID("duck_parade")
    public static let brainFreeze = EffectID("brain_freeze")
    public static let spotlight = EffectID("spotlight")
    public static let bubbleTea = EffectID("bubble_tea")
    public static let campfire = EffectID("campfire")
    public static let solarEclipse = EffectID("solar_eclipse")
    public static let sakuraNight = EffectID("sakura_night")
    public static let coralReef = EffectID("coral_reef")
    public static let alpineGust = EffectID("alpine_gust")
    public static let dragonFlight = EffectID("dragon_flight")
    public static let prismBeam = EffectID("prism_beam")
    public static let spellbook = EffectID("spellbook")
    public static let blackHole = EffectID("black_hole")
    public static let shieldUp = EffectID("shield_up")
    public static let housewarming = EffectID("housewarming")
    public static let firstPlace = EffectID("first_place")
    public static let newJourney = EffectID("new_journey")
    // iOS-first expansion, Wave A (docs/effects/expansion/HALO_EFFECTS_EXPANSION_PLAN.md).
    public static let blowCandles = EffectID("blow_candles")
    public static let babyArrival = EffectID("baby_arrival")
    public static let paperCranes = EffectID("paper_cranes")
    public static let sunAfterRain = EffectID("sun_after_rain")
    public static let morningFog = EffectID("morning_fog")
    public static let genieLamp = EffectID("genie_lamp")
    public static let lighthouse = EffectID("lighthouse")
    public static let umbrella = EffectID("umbrella")
    public static let puzzlePiece = EffectID("puzzle_piece")
    public static let kiteFestival = EffectID("kite_festival")
    public static let promotion = EffectID("promotion")
    public static let retirement = EffectID("retirement")
    public static let cheerSquad = EffectID("cheer_squad")
    public static let firstDay = EffectID("first_day")
    public static let goldenTicket = EffectID("golden_ticket")
    public static let missYou = EffectID("miss_you")
    public static let lovebirds = EffectID("lovebirds")
    public static let lovePotion = EffectID("love_potion")
    public static let loveSong = EffectID("love_song")
    public static let chocolateBox = EffectID("chocolate_box")
    public static let jarOfHearts = EffectID("jar_of_hearts")
    public static let honeyDrip = EffectID("honey_drip")
    public static let plotTwist = EffectID("plot_twist")
    public static let paperPlanes = EffectID("paper_planes")
    public static let dinoStomp = EffectID("dino_stomp")
    public static let bullseye = EffectID("bullseye")
    public static let peekaboo = EffectID("peekaboo")
    public static let bananaSlip = EffectID("banana_slip")
    public static let frogHop = EffectID("frog_hop")
    public static let jackpot = EffectID("jackpot")
    public static let rainyWindow = EffectID("rainy_window")
    public static let nightOwl = EffectID("night_owl")
    public static let stormy = EffectID("stormy")
    public static let daydream = EffectID("daydream")
    public static let inTheZone = EffectID("in_the_zone")
    public static let slowSunday = EffectID("slow_sunday")
    public static let brewCalm = EffectID("brew_calm")
    public static let thunderstorm = EffectID("thunderstorm")
    public static let goldenFields = EffectID("golden_fields")
    public static let glowForest = EffectID("glow_forest")
    public static let beeBuzz = EffectID("bee_buzz")
    public static let whaleSong = EffectID("whale_song")
    public static let desertHeat = EffectID("desert_heat")
    public static let waterfall = EffectID("waterfall")
    public static let fairyDust = EffectID("fairy_dust")
    public static let constellation = EffectID("constellation")
    public static let planetRings = EffectID("planet_rings")
    public static let unicornDash = EffectID("unicorn_dash")
    public static let magicMirror = EffectID("magic_mirror")
    public static let levitation = EffectID("levitation")
    public static let moonPhases = EffectID("moon_phases")
    public static let proudOfYou = EffectID("proud_of_you")
    public static let carePackage = EffectID("care_package")
    public static let finishLine = EffectID("finish_line")
    public static let studyBuddy = EffectID("study_buddy")
    public static let summit = EffectID("summit")
    public static let eventHorizon = EffectID("event_horizon")
    public static let rift = EffectID("rift")
    public static let explosion = EffectID("explosion")
    public static let fireAndSmoke = EffectID("fire_and_smoke")
    public static let energyShield = EffectID("energy_shield")
    public static let disintegrate = EffectID("disintegrate")
    public static let grandFinale = EffectID("grand_finale")
    public static let tidalWave = EffectID("tidal_wave")
    // Halo FX v1.0 catalogue (evan1ee/halo-emoji spec/catalogue/v1.json); mind_blown, tidal_wave, energy_shield and
    // rocket_launch were already here and were redefined there (halo-emoji ADR-0027).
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
    public static let gratitudeBurst = EffectID("gratitude_burst")
    public static let bombExplosion = EffectID("bomb_explosion")
    public static let impactExplosion = EffectID("impact_explosion")
    public static let lightningStrike = EffectID("lightning_strike")
    public static let infernoBurst = EffectID("inferno_burst")
    public static let tornadoChaos = EffectID("tornado_chaos")
    public static let freezeBlast = EffectID("freeze_blast")
    public static let meteorImpact = EffectID("meteor_impact")
    public static let royalCrown = EffectID("royal_crown")
    public static let moneyRain = EffectID("money_rain")
    public static let diamondGlory = EffectID("diamond_glory")
    public static let roseGift = EffectID("rose_gift")
    public static let frostExplosion = EffectID("frost_explosion")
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
/// in the picker, and where it plays. Its picture, sound and buzz live in Halo FX's `EffectRegistry` (package `halo-emoji`) under the same ID.
public struct EffectDescriptor: Sendable, Equatable, Identifiable {
    public let id: EffectID
    public let emoji: String
    public let defaultSentence: String
    public let category: EffectCategory
    public let presentation: EffectPresentation
}

/// Every effect this client can send and play, in picker order. Adding one: a descriptor here, a choreography or recipe in
/// Halo FX (`evan1ee/halo-emoji`) registered in its `EffectRegistry`, and its name in FeatureTimeline.
public enum EffectCatalog {
    /// The four effects the More tab offers when there are no favourites (and the original four effects every Halo version knows).
    public static let classics: [EffectID] = [.heart, .celebration, .fireworks, .firecrackers]

    public static let all: [EffectDescriptor] = [
        .init(id: .fireAndIceFight, emoji: "⚔️", defaultSentence: "started a Fire vs Ice battle", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .emojiFight, emoji: "🥊", defaultSentence: "started an Emoji Fight", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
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
        // Expanded Pack 2 — Celebrate
        .init(id: .cheers, emoji: "🍻", defaultSentence: "raised a glass", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .pinata, emoji: "🪅", defaultSentence: "smashed a piñata", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .diwaliLamps, emoji: "🪔", defaultSentence: "lit festival lamps", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .fullMoon, emoji: "🌕", defaultSentence: "sent a harvest moon", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 2 — Love & Romance
        .init(id: .cupidArrow, emoji: "💘", defaultSentence: "shot Cupid's arrow", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .blush, emoji: "😊", defaultSentence: "is blushing", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .redThread, emoji: "🪢", defaultSentence: "sent a thread of fate", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .slowDance, emoji: "💃", defaultSentence: "asked for a slow dance", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 2 — Fun
        .init(id: .micDrop, emoji: "🎤", defaultSentence: "dropped the mic", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .chefsKiss, emoji: "🤌", defaultSentence: "gave a chef's kiss", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .ninjaVanish, emoji: "🥷", defaultSentence: "vanished in a puff of smoke", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .redAlert, emoji: "🚨", defaultSentence: "sounded the alarm", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 2 — Mood
        .init(id: .musicVibe, emoji: "🎵", defaultSentence: "is vibing to music", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .zenLotus, emoji: "🪷", defaultSentence: "sent calm vibes", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .recharge, emoji: "🔋", defaultSentence: "is recharging", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .sunsetGlow, emoji: "🌅", defaultSentence: "sent a sunset", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 2 — Nature & Seasons
        .init(id: .jellyfish, emoji: "🪼", defaultSentence: "sent glowing jellyfish", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .tropicalBloom, emoji: "🌺", defaultSentence: "sent tropical vibes", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .springSprout, emoji: "🌱", defaultSentence: "sent fresh spring energy", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .volcano, emoji: "🌋", defaultSentence: "erupted", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 2 — Magic
        .init(id: .portal, emoji: "🌀", defaultSentence: "opened a portal", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .phoenix, emoji: "🐦‍🔥", defaultSentence: "summoned a phoenix", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .timeWarp, emoji: "⏳", defaultSentence: "bent time", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .glitchRain, emoji: "👾", defaultSentence: "entered the matrix", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 2 — Support
        .init(id: .fistBump, emoji: "👊", defaultSentence: "sent a fist bump", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .rocketLaunch, emoji: "🚀", defaultSentence: "launched a rocket", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .warmBowl, emoji: "🍜", defaultSentence: "sent a warm meal", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .goldStar, emoji: "⭐", defaultSentence: "gave you a gold star", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 3 — Celebrate
        .init(id: .weddingBells, emoji: "🔔", defaultSentence: "rang wedding bells", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .ribbonCut, emoji: "🎀", defaultSentence: "cut the ribbon", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .pizzaParty, emoji: "🍕", defaultSentence: "started a pizza party", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .crownRoyalty, emoji: "👑", defaultSentence: "crowned you royalty", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 3 — Love & Romance
        .init(id: .loveLock, emoji: "🔒", defaultSentence: "locked in love", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .cuddleBear, emoji: "🧸", defaultSentence: "sent a cuddle bear", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .starryKiss, emoji: "😘", defaultSentence: "blew a starry kiss", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .foreverInfinity, emoji: "♾️", defaultSentence: "sent endless love", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 3 — Fun
        .init(id: .drumroll, emoji: "🥁", defaultSentence: "started a drumroll", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .levelUp, emoji: "🎮", defaultSentence: "leveled up!", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .facepalm, emoji: "🤦", defaultSentence: "facepalmed", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .duckParade, emoji: "🦆", defaultSentence: "sent a duck parade", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 3 — Mood
        .init(id: .brainFreeze, emoji: "🥶", defaultSentence: "got brain freeze", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .spotlight, emoji: "🎭", defaultSentence: "stepped into the spotlight", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .bubbleTea, emoji: "🧋", defaultSentence: "sent bubble tea", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .campfire, emoji: "🏕️", defaultSentence: "lit a campfire", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 3 — Nature & Seasons
        .init(id: .solarEclipse, emoji: "🌑", defaultSentence: "sent a solar eclipse", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .sakuraNight, emoji: "🎋", defaultSentence: "sent a moonlit breeze", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .coralReef, emoji: "🐠", defaultSentence: "dove into a coral reef", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .alpineGust, emoji: "🏔️", defaultSentence: "sent a mountain snowstorm", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 3 — Magic
        .init(id: .dragonFlight, emoji: "🐉", defaultSentence: "summoned a dragon", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .prismBeam, emoji: "💎", defaultSentence: "refracted a prism beam", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .spellbook, emoji: "📖", defaultSentence: "opened a spellbook", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .blackHole, emoji: "🕳️", defaultSentence: "opened a black hole", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Expanded Pack 3 — Support
        .init(id: .shieldUp, emoji: "🛡️", defaultSentence: "has your back", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .housewarming, emoji: "🏡", defaultSentence: "wished you a warm home", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .firstPlace, emoji: "🥇", defaultSentence: "awarded first place", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .newJourney, emoji: "🧭", defaultSentence: "wished you bon voyage", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // iOS-first expansion, Wave A.
        .init(id: .blowCandles, emoji: "🕯️", defaultSentence: "made a wish", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .babyArrival, emoji: "🍼", defaultSentence: "welcomed a little one", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .paperCranes, emoji: "🦢", defaultSentence: "folded you paper cranes", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .sunAfterRain, emoji: "🌤️", defaultSentence: "is feeling brighter", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .morningFog, emoji: "🌫️", defaultSentence: "sent a misty morning", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .genieLamp, emoji: "🧞", defaultSentence: "granted your wish", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .lighthouse, emoji: "🗼", defaultSentence: "is a light for you", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .umbrella, emoji: "☂️", defaultSentence: "has you covered", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .puzzlePiece, emoji: "🧩", defaultSentence: "is your missing piece", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .kiteFestival, emoji: "🪁", defaultSentence: "flew kites with you", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .promotion, emoji: "💼", defaultSentence: "got the promotion", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .retirement, emoji: "🎣", defaultSentence: "started retirement", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .cheerSquad, emoji: "📣", defaultSentence: "is cheering you on", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .firstDay, emoji: "🎒", defaultSentence: "is starting something new", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .goldenTicket, emoji: "🎫", defaultSentence: "got the golden ticket", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .missYou, emoji: "🥺", defaultSentence: "misses you", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .lovebirds, emoji: "🕊️", defaultSentence: "sent lovebirds", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .lovePotion, emoji: "🧪", defaultSentence: "brewed a love potion", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .loveSong, emoji: "🎻", defaultSentence: "serenaded you", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .chocolateBox, emoji: "🍫", defaultSentence: "sent chocolates", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .jarOfHearts, emoji: "🫙", defaultSentence: "filled a jar with love", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .honeyDrip, emoji: "🍯", defaultSentence: "calls you honey", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .plotTwist, emoji: "😱", defaultSentence: "didn't see that coming", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .paperPlanes, emoji: "✈️", defaultSentence: "sent paper planes", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .dinoStomp, emoji: "🦖", defaultSentence: "stomped in", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .bullseye, emoji: "🎯", defaultSentence: "nailed it", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .peekaboo, emoji: "🙈", defaultSentence: "is peeking at you", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .bananaSlip, emoji: "🍌", defaultSentence: "slipped on a banana", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .frogHop, emoji: "🐸", defaultSentence: "hopped in", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .jackpot, emoji: "🎰", defaultSentence: "hit the jackpot", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .rainyWindow, emoji: "🪟", defaultSentence: "is watching the rain", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .nightOwl, emoji: "🦉", defaultSentence: "is up late", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .stormy, emoji: "🌩️", defaultSentence: "is feeling stormy", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .daydream, emoji: "💭", defaultSentence: "is daydreaming", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .inTheZone, emoji: "🧠", defaultSentence: "is in the zone", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .slowSunday, emoji: "🛋️", defaultSentence: "is having a lazy day", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .brewCalm, emoji: "🫖", defaultSentence: "is brewing some calm", category: .mood, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .thunderstorm, emoji: "⛈️", defaultSentence: "brought the storm", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .goldenFields, emoji: "🌾", defaultSentence: "sent golden fields", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .glowForest, emoji: "🍄", defaultSentence: "found a glowing forest", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .beeBuzz, emoji: "🐝", defaultSentence: "is busy as a bee", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .whaleSong, emoji: "🐋", defaultSentence: "sent a whale song", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .desertHeat, emoji: "🌵", defaultSentence: "sent desert heat", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .waterfall, emoji: "🏞️", defaultSentence: "sent a waterfall", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .fairyDust, emoji: "🧚", defaultSentence: "sprinkled fairy dust", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .constellation, emoji: "🔭", defaultSentence: "wrote in the stars", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .planetRings, emoji: "🪐", defaultSentence: "sent you into orbit", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .unicornDash, emoji: "🦄", defaultSentence: "galloped by on a unicorn", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .magicMirror, emoji: "🪞", defaultSentence: "showed you a magic mirror", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .levitation, emoji: "🪶", defaultSentence: "made everything float", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .moonPhases, emoji: "🌗", defaultSentence: "turned the moon", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .proudOfYou, emoji: "🏅", defaultSentence: "is so proud of you", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .carePackage, emoji: "📦", defaultSentence: "sent a care package", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .finishLine, emoji: "🏁", defaultSentence: "says you're almost there", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .studyBuddy, emoji: "📚", defaultSentence: "is cheering on your studies", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .summit, emoji: "⛰️", defaultSentence: "says you reached the top", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .eventHorizon, emoji: "⚫", defaultSentence: "opened an event horizon", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .rift, emoji: "💫", defaultSentence: "opened a rift", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .explosion, emoji: "💣", defaultSentence: "set off an explosion", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .fireAndSmoke, emoji: "🪵", defaultSentence: "lit a fire", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .energyShield, emoji: "⚛️", defaultSentence: "raised an energy shield", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .disintegrate, emoji: "🫥", defaultSentence: "turned to dust", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .grandFinale, emoji: "🎇", defaultSentence: "sent a grand finale", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .tidalWave, emoji: "🏄", defaultSentence: "sent a tidal wave", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        // Halo FX v1.0 catalogue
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
        .init(id: .gratitudeBurst, emoji: "🙏", defaultSentence: "is grateful", category: .support, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .bombExplosion, emoji: "💣", defaultSentence: "dropped a bomb", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .impactExplosion, emoji: "💥", defaultSentence: "hit hard", category: .fun, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .lightningStrike, emoji: "⚡", defaultSentence: "called down lightning", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .infernoBurst, emoji: "🔥", defaultSentence: "set the chat on fire", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .tornadoChaos, emoji: "🌪️", defaultSentence: "unleashed a tornado", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .freezeBlast, emoji: "🧊", defaultSentence: "froze everything", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .meteorImpact, emoji: "☄️", defaultSentence: "called down a meteor", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .royalCrown, emoji: "👑", defaultSentence: "crowned someone", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .moneyRain, emoji: "💸", defaultSentence: "made it rain money", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .diamondGlory, emoji: "💎", defaultSentence: "sent a diamond", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .roseGift, emoji: "🌹", defaultSentence: "sent a rose", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .frostExplosion, emoji: "❄️", defaultSentence: "sent a blast of frost", category: .nature, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .surpriseParty, emoji: "🎊", defaultSentence: "threw a surprise party", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .wiltingRose, emoji: "🥀", defaultSentence: "sent a wilting rose", category: .love, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .hatTrick, emoji: "🪄", defaultSentence: "pulled off a hat trick", category: .magic, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
        .init(id: .discoDancer, emoji: "🕺", defaultSentence: "hit the disco floor", category: .celebrate, presentation: .fullScreen),  // l10n:exempt: message body sent to other clients
    ]

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static func descriptor(_ id: EffectID) -> EffectDescriptor? { byID[id] }

    /// What the picker offers: the Halo Emoji v1.0 catalogue (evan1ee/halo-emoji `spec/catalogue/v1.json`, played from its
    /// Schema 5 recipes), in its order. Every
    /// other effect in `all` stays playable, so a show sent by an older Halo still plays when it arrives.
    public static let offered: [EffectID] = [
        .fireworkBurst, .celebrationBurst, .firecrackerBurst, .redEnvelopeRain, .victoryBurst,
        .heartExplosion, .kissBurst, .warmHug, .heartbreak, .loveSupport,
        .laughExplosion, .cryingRain, .rageBurst, .mindBlown, .gratitudeBurst,
        .bombExplosion, .emojiFight, .lightningStrike, .infernoBurst, .tidalWave,
        .fireAndIceFight, .tornadoChaos, .meteorImpact, .energyShield, .frostExplosion,
        .rocketLaunch, .royalCrown, .moneyRain, .diamondGlory, .roseGift,
        .surpriseParty, .wiltingRose, .hatTrick, .discoDancer,
    ]
    private static let offeredSet = Set(offered)

    /// Whether the picker offers `id` (favourites and recents of retired effects are hidden, not deleted).
    public static func isOffered(_ id: EffectID) -> Bool { offeredSet.contains(id) }

    /// The offered effects of one category, in `offered` order.
    public static func effects(in category: EffectCategory) -> [EffectDescriptor] {
        offered.compactMap(descriptor).filter { $0.category == category }
    }

    /// Express's showcase: the signature effects.
    public static let featured: [EffectID] = [.fireworkBurst, .heartExplosion, .warmHug, .laughExplosion, .lightningStrike, .tidalWave, .rocketLaunch, .diamondGlory]

    /// Effects for occasions, in Express order.
    /// The collections the picker shows: each narrowed to offered effects, and only while that still leaves a choice of three.
    public static var offeredCollections: [EffectCollection] {
        collections.compactMap { collection in
            let effects = collection.effects.filter(isOffered)
            return effects.count >= 3 ? EffectCollection(id: collection.id, emoji: collection.emoji, effects: effects) : nil
        }
    }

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
        .init(id: "hangout", emoji: "🍻", effects: [.cheers, .popcornPop, .musicVibe, .discoBall, .lol, .warmBowl]),
        .init(id: "hype", emoji: "🚀", effects: [.rocketLaunch, .micDrop, .fistBump, .firedUp, .victory, .goldStar]),
        .init(id: "chill", emoji: "🪷", effects: [.zenLotus, .sunsetGlow, .cozySteam, .jellyfish, .rain, .recharge]),
        .init(id: "festivals", emoji: "🪔", effects: [.diwaliLamps, .fullMoon, .skyLanterns, .redEnvelopes, .fireworks, .holidayLights]),
        .init(id: "gaming", emoji: "🎮", effects: [.levelUp, .firstPlace, .crownRoyalty, .drumroll, .micDrop, .victory]),
        .init(id: "cozy", emoji: "🧋", effects: [.bubbleTea, .pizzaParty, .campfire, .warmBowl, .cozySteam, .cuddleBear]),
        .init(id: "cosmos", emoji: "🐉", effects: [.dragonFlight, .solarEclipse, .blackHole, .phoenix, .portal, .prismBeam]),
        .init(id: "milestones", emoji: "🎀", effects: [.ribbonCut, .weddingBells, .housewarming, .newJourney, .graduationCaps, .rocketLaunch]),
    ]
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
        // Any effect carrying a message plays full-screen so the formed text has room to read; without a message, the
        // catalog's original presentation (including inline sparkles) is untouched.
        let presentation: EffectPresentation = message != nil ? .fullScreen : descriptor.presentation
        return EffectRequest(id: eventID, effect: descriptor.id, seed: EffectModule.seed(of: root, eventID: eventID),
                             variation: EffectModule.variation(of: root), intensity: EffectIntensity(wire: root.intensity), presentation: presentation, message: message)
    }
}
