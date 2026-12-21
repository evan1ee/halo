#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFX
import HaloFXArchive
import HaloFoundation
import SwiftUI

/// Names and labels of effects for people (the wire names are `EffectID`s, the fallback text is English).
enum EffectText {
    static func emoji(_ effect: EffectID) -> String { EffectCatalog.descriptor(effect)?.emoji ?? "✨" }  // l10n:exempt: emoji

    static func name(_ effect: EffectID) -> String {
        switch effect {
        case .fireAndIceFight: String(localized: "Fire vs Ice", bundle: .module)
        case .emojiFight: String(localized: "Emoji Fight", bundle: .module)
        case .heartbreak: String(localized: "Heartbreak", bundle: .module)
        case .loveSupport: String(localized: "Love & Support", bundle: .module)
        case .cryingRain: String(localized: "Crying Rain", bundle: .module)
        case .rageBurst: String(localized: "Rage Burst", bundle: .module)
        case .tornadoChaos: String(localized: "Tornado", bundle: .module)
        case .heart: String(localized: "Love", bundle: .module)
        case .celebration: String(localized: "Celebration", bundle: .module)
        case .fireworks: String(localized: "Fireworks", bundle: .module)
        case .firecrackers: String(localized: "Firecrackers", bundle: .module)
        case .heartRain: String(localized: "Heart Rain", bundle: .module)
        case .hug: String(localized: "Hug", bundle: .module)
        case .starShower: String(localized: "Star Shower", bundle: .module)
        case .cherryBlossom: String(localized: "Cherry Blossom", bundle: .module)
        case .balloons: String(localized: "Balloons", bundle: .module)
        case .snow: String(localized: "Snow", bundle: .module)
        case .sparkles: String(localized: "Sparkles", bundle: .module)
        case .champagne: String(localized: "Champagne", bundle: .module)
        case .goldenRain: String(localized: "Golden Rain", bundle: .module)
        case .victory: String(localized: "Victory", bundle: .module)
        case .heartbeat: String(localized: "Heartbeat", bundle: .module)
        case .rosePetals: String(localized: "Rose Petals", bundle: .module)
        case .loveBubbles: String(localized: "Love Bubbles", bundle: .module)
        case .lol: String(localized: "LOL Storm", bundle: .module)
        case .boom: String(localized: "BOOM", bundle: .module)
        case .slap: String(localized: "Cartoon Slap", bundle: .module)
        case .sunshine: String(localized: "Sunshine", bundle: .module)
        case .rain: String(localized: "Rainy Mood", bundle: .module)
        case .goodNight: String(localized: "Good Night", bundle: .module)
        case .firedUp: String(localized: "Fired Up", bundle: .module)
        case .mindBlown: String(localized: "Mind Blown", bundle: .module)
        case .autumnLeaves: String(localized: "Autumn Leaves", bundle: .module)
        case .butterflies: String(localized: "Butterflies", bundle: .module)
        case .fireflies: String(localized: "Fireflies", bundle: .module)
        case .lightning: String(localized: "Lightning", bundle: .module)
        case .aurora: String(localized: "Aurora", bundle: .module)
        case .highFive: String(localized: "High Five", bundle: .module)
        case .thankYou: String(localized: "Thank You", bundle: .module)
        case .youGotThis: String(localized: "You Got This", bundle: .module)
        case .birthdayCake: String(localized: "Birthday Cake", bundle: .module)
        case .skyLanterns: String(localized: "Sky Lanterns", bundle: .module)
        case .redEnvelopes: String(localized: "Red Envelopes", bundle: .module)
        case .discoBall: String(localized: "Disco Ball", bundle: .module)
        case .flyingKisses: String(localized: "Flying Kisses", bundle: .module)
        case .loveLetter: String(localized: "Love Letter", bundle: .module)
        case .ringSparkle: String(localized: "Ring Sparkle", bundle: .module)
        case .ghostBoo: String(localized: "Ghost Boo", bundle: .module)
        case .popcornPop: String(localized: "Popcorn Pop", bundle: .module)
        case .makeItRain: String(localized: "Make It Rain", bundle: .module)
        case .sillyHonk: String(localized: "Silly Honk", bundle: .module)
        case .freeze: String(localized: "Freeze", bundle: .module)
        case .windGust: String(localized: "Wind Gust", bundle: .module)
        case .rainbow: String(localized: "Rainbow", bundle: .module)
        case .cozySteam: String(localized: "Cozy Steam", bundle: .module)
        case .sleepyZzz: String(localized: "Sleepy Zzz", bundle: .module)
        case .steamPuff: String(localized: "Steam Puff", bundle: .module)
        case .oceanWave: String(localized: "Ocean Wave", bundle: .module)
        case .dandelionWishes: String(localized: "Dandelion Wishes", bundle: .module)
        case .luckyClovers: String(localized: "Lucky Clovers", bundle: .module)
        case .spookyBats: String(localized: "Spooky Bats", bundle: .module)
        case .holidayLights: String(localized: "Holiday Lights", bundle: .module)
        case .crystalAura: String(localized: "Crystal Aura", bundle: .module)
        case .magicWand: String(localized: "Magic Wand", bundle: .module)
        case .ufoBeam: String(localized: "UFO Beam", bundle: .module)
        case .comet: String(localized: "Comet", bundle: .module)
        case .standingOvation: String(localized: "Standing Ovation", bundle: .module)
        case .flowerBouquet: String(localized: "Flower Bouquet", bundle: .module)
        case .getWellSoon: String(localized: "Get Well Soon", bundle: .module)
        case .graduationCaps: String(localized: "Graduation Caps", bundle: .module)
        case .cheers: String(localized: "Cheers", bundle: .module)
        case .pinata: String(localized: "Piñata", bundle: .module)
        case .diwaliLamps: String(localized: "Diwali Lamps", bundle: .module)
        case .fullMoon: String(localized: "Full Moon", bundle: .module)
        case .cupidArrow: String(localized: "Cupid's Arrow", bundle: .module)
        case .blush: String(localized: "Blush", bundle: .module)
        case .redThread: String(localized: "Red Thread", bundle: .module)
        case .slowDance: String(localized: "Slow Dance", bundle: .module)
        case .micDrop: String(localized: "Mic Drop", bundle: .module)
        case .chefsKiss: String(localized: "Chef's Kiss", bundle: .module)
        case .ninjaVanish: String(localized: "Ninja Vanish", bundle: .module)
        case .redAlert: String(localized: "Red Alert", bundle: .module)
        case .musicVibe: String(localized: "Music Vibe", bundle: .module)
        case .zenLotus: String(localized: "Zen Lotus", bundle: .module)
        case .recharge: String(localized: "Recharge", bundle: .module)
        case .sunsetGlow: String(localized: "Sunset Glow", bundle: .module)
        case .jellyfish: String(localized: "Jellyfish", bundle: .module)
        case .tropicalBloom: String(localized: "Tropical Bloom", bundle: .module)
        case .springSprout: String(localized: "Spring Sprout", bundle: .module)
        case .volcano: String(localized: "Volcano", bundle: .module)
        case .portal: String(localized: "Portal", bundle: .module)
        case .phoenix: String(localized: "Phoenix", bundle: .module)
        case .timeWarp: String(localized: "Time Warp", bundle: .module)
        case .glitchRain: String(localized: "Glitch Rain", bundle: .module)
        case .fistBump: String(localized: "Fist Bump", bundle: .module)
        case .rocketLaunch: String(localized: "Rocket Launch", bundle: .module)
        case .warmBowl: String(localized: "Warm Bowl", bundle: .module)
        case .goldStar: String(localized: "Gold Star", bundle: .module)
        case .weddingBells: String(localized: "Wedding Bells", bundle: .module)
        case .ribbonCut: String(localized: "Ribbon Cut", bundle: .module)
        case .pizzaParty: String(localized: "Pizza Party", bundle: .module)
        case .crownRoyalty: String(localized: "Crown Royalty", bundle: .module)
        case .loveLock: String(localized: "Love Lock", bundle: .module)
        case .cuddleBear: String(localized: "Cuddle Bear", bundle: .module)
        case .starryKiss: String(localized: "Starry Kiss", bundle: .module)
        case .foreverInfinity: String(localized: "Forever Infinity", bundle: .module)
        case .drumroll: String(localized: "Drumroll", bundle: .module)
        case .levelUp: String(localized: "Level Up", bundle: .module)
        case .facepalm: String(localized: "Facepalm", bundle: .module)
        case .duckParade: String(localized: "Duck Parade", bundle: .module)
        case .brainFreeze: String(localized: "Brain Freeze", bundle: .module)
        case .spotlight: String(localized: "Spotlight", bundle: .module)
        case .bubbleTea: String(localized: "Bubble Tea", bundle: .module)
        case .campfire: String(localized: "Campfire", bundle: .module)
        case .solarEclipse: String(localized: "Solar Eclipse", bundle: .module)
        case .sakuraNight: String(localized: "Sakura Night", bundle: .module)
        case .coralReef: String(localized: "Coral Reef", bundle: .module)
        case .alpineGust: String(localized: "Alpine Gust", bundle: .module)
        case .dragonFlight: String(localized: "Dragon Flight", bundle: .module)
        case .prismBeam: String(localized: "Prism Beam", bundle: .module)
        case .spellbook: String(localized: "Spellbook", bundle: .module)
        case .blackHole: String(localized: "Black Hole", bundle: .module)
        case .shieldUp: String(localized: "Shield Up", bundle: .module)
        case .housewarming: String(localized: "Housewarming", bundle: .module)
        case .firstPlace: String(localized: "First Place", bundle: .module)
        case .newJourney: String(localized: "New Journey", bundle: .module)
        case .blowCandles: String(localized: "Make a Wish", bundle: .module)
        case .babyArrival: String(localized: "Baby Arrival", bundle: .module)
        case .paperCranes: String(localized: "Paper Cranes", bundle: .module)
        case .sunAfterRain: String(localized: "Sun After Rain", bundle: .module)
        case .morningFog: String(localized: "Morning Fog", bundle: .module)
        case .genieLamp: String(localized: "Genie Lamp", bundle: .module)
        case .lighthouse: String(localized: "Lighthouse", bundle: .module)
        case .umbrella: String(localized: "Umbrella", bundle: .module)
        case .puzzlePiece: String(localized: "Missing Piece", bundle: .module)
        case .kiteFestival: String(localized: "Kite Festival", bundle: .module)
        case .promotion: String(localized: "Promotion", bundle: .module)
        case .retirement: String(localized: "Retirement", bundle: .module)
        case .cheerSquad: String(localized: "Cheer Squad", bundle: .module)
        case .firstDay: String(localized: "First Day", bundle: .module)
        case .goldenTicket: String(localized: "Golden Ticket", bundle: .module)
        case .missYou: String(localized: "Miss You", bundle: .module)
        case .lovebirds: String(localized: "Lovebirds", bundle: .module)
        case .lovePotion: String(localized: "Love Potion", bundle: .module)
        case .loveSong: String(localized: "Love Song", bundle: .module)
        case .chocolateBox: String(localized: "Chocolate Box", bundle: .module)
        case .jarOfHearts: String(localized: "Jar of Hearts", bundle: .module)
        case .honeyDrip: String(localized: "Honey Drip", bundle: .module)
        case .plotTwist: String(localized: "Plot Twist", bundle: .module)
        case .paperPlanes: String(localized: "Paper Planes", bundle: .module)
        case .dinoStomp: String(localized: "Dino Stomp", bundle: .module)
        case .bullseye: String(localized: "Bullseye", bundle: .module)
        case .peekaboo: String(localized: "Peekaboo", bundle: .module)
        case .bananaSlip: String(localized: "Banana Slip", bundle: .module)
        case .frogHop: String(localized: "Frog Hop", bundle: .module)
        case .jackpot: String(localized: "Jackpot", bundle: .module)
        case .rainyWindow: String(localized: "Rainy Window", bundle: .module)
        case .nightOwl: String(localized: "Night Owl", bundle: .module)
        case .stormy: String(localized: "Stormy", bundle: .module)
        case .daydream: String(localized: "Daydream", bundle: .module)
        case .inTheZone: String(localized: "In the Zone", bundle: .module)
        case .slowSunday: String(localized: "Slow Sunday", bundle: .module)
        case .brewCalm: String(localized: "Brew Calm", bundle: .module)
        case .thunderstorm: String(localized: "Thunderstorm", bundle: .module)
        case .goldenFields: String(localized: "Golden Fields", bundle: .module)
        case .glowForest: String(localized: "Glow Forest", bundle: .module)
        case .beeBuzz: String(localized: "Bee Buzz", bundle: .module)
        case .whaleSong: String(localized: "Whale Song", bundle: .module)
        case .desertHeat: String(localized: "Desert Heat", bundle: .module)
        case .waterfall: String(localized: "Waterfall", bundle: .module)
        case .fairyDust: String(localized: "Fairy Dust", bundle: .module)
        case .constellation: String(localized: "Constellation", bundle: .module)
        case .planetRings: String(localized: "Planet Rings", bundle: .module)
        case .unicornDash: String(localized: "Unicorn Dash", bundle: .module)
        case .magicMirror: String(localized: "Magic Mirror", bundle: .module)
        case .levitation: String(localized: "Levitation", bundle: .module)
        case .moonPhases: String(localized: "Moon Phases", bundle: .module)
        case .proudOfYou: String(localized: "Proud of You", bundle: .module)
        case .carePackage: String(localized: "Care Package", bundle: .module)
        case .finishLine: String(localized: "Finish Line", bundle: .module)
        case .studyBuddy: String(localized: "Study Buddy", bundle: .module)
        case .summit: String(localized: "Summit", bundle: .module)
        case .eventHorizon: String(localized: "Event Horizon", bundle: .module)
        case .rift: String(localized: "Rift", bundle: .module)
        case .explosion: String(localized: "Explosion", bundle: .module)
        case .fireAndSmoke: String(localized: "Fire and Smoke", bundle: .module)
        case .energyShield: String(localized: "Energy Shield", bundle: .module)
        case .disintegrate: String(localized: "Disintegrate", bundle: .module)
        case .grandFinale: String(localized: "Grand Finale", bundle: .module)
        case .tidalWave: String(localized: "Tidal Wave", bundle: .module)
        case .fireworkBurst: String(localized: "Fireworks", bundle: .module)
        case .celebrationBurst: String(localized: "Celebration", bundle: .module)
        case .firecrackerBurst: String(localized: "Firecrackers", bundle: .module)
        case .redEnvelopeRain: String(localized: "Red Envelope Rain", bundle: .module)
        case .victoryBurst: String(localized: "Victory", bundle: .module)
        case .heartExplosion: String(localized: "Heart Explosion", bundle: .module)
        case .kissBurst: String(localized: "Kiss", bundle: .module)
        case .warmHug: String(localized: "Warm Hug", bundle: .module)
        case .heartbreak: String(localized: "Heartbreak", bundle: .module)
        case .loveSupport: String(localized: "Love & Support", bundle: .module)
        case .laughExplosion: String(localized: "Laugh Explosion", bundle: .module)
        case .cryingRain: String(localized: "Crying Rain", bundle: .module)
        case .rageBurst: String(localized: "Rage Burst", bundle: .module)
        case .gratitudeBurst: String(localized: "Gratitude", bundle: .module)
        case .bombExplosion: String(localized: "Bomb Explosion", bundle: .module)
        case .impactExplosion: String(localized: "Impact Explosion", bundle: .module)
        case .lightningStrike: String(localized: "Lightning Strike", bundle: .module)
        case .infernoBurst: String(localized: "Inferno", bundle: .module)
        case .tornadoChaos: String(localized: "Tornado", bundle: .module)
        case .freezeBlast: String(localized: "Freeze Blast", bundle: .module)
        case .meteorImpact: String(localized: "Meteor Impact", bundle: .module)
        case .royalCrown: String(localized: "Royal Crown", bundle: .module)
        case .moneyRain: String(localized: "Money Rain", bundle: .module)
        case .diamondGlory: String(localized: "Diamond Glory", bundle: .module)
        case .roseGift: String(localized: "Rose Gift", bundle: .module)
        case .frostExplosion: String(localized: "Frost Explosion", bundle: .module)
        case .surpriseParty: String(localized: "Surprise!", bundle: .module)
        case .wiltingRose: String(localized: "Wilting Rose", bundle: .module)
        case .hatTrick: String(localized: "Hat Trick", bundle: .module)
        case .discoDancer: String(localized: "Disco Solo", bundle: .module)
        default: String(localized: "Effect", bundle: .module)
        }
    }

    /// One line on what the effect does, for the picker and search.
    static func summary(_ effect: EffectID) -> String {
        switch effect {
        case .fireAndIceFight: String(localized: "Fire and Ice clash in an elemental battle with flames, frost lightning, and steam", bundle: .module)
        case .emojiFight: String(localized: "Two angry faces charge into a cartoon brawl of dust, fists and stars", bundle: .module)
        case .heart: String(localized: "A big heart that beats with love", bundle: .module)
        case .celebration: String(localized: "Confetti cannons and party poppers", bundle: .module)
        case .fireworks: String(localized: "Rockets, whistles and booming shells", bundle: .module)
        case .firecrackers: String(localized: "Strings of crackers snapping and popping", bundle: .module)
        case .heartRain: String(localized: "Hearts of every size drifting down", bundle: .module)
        case .hug: String(localized: "Warm arms close in for a squeeze", bundle: .module)
        case .starShower: String(localized: "Meteors streaking across a night sky", bundle: .module)
        case .cherryBlossom: String(localized: "Petals carried on a spring breeze", bundle: .module)
        case .balloons: String(localized: "A bunch of balloons floating up and popping", bundle: .module)
        case .snow: String(localized: "Snowflakes drifting softly down", bundle: .module)
        case .sparkles: String(localized: "A little glitter on the message itself", bundle: .module)
        case .champagne: String(localized: "Pop the cork, then golden spray and fizz", bundle: .module)
        case .goldenRain: String(localized: "Gold streaks and glitter falling at dusk", bundle: .module)
        case .victory: String(localized: "A fanfare and a trophy in a blaze of gold", bundle: .module)
        case .heartbeat: String(localized: "One heart beating for them, lub-dub", bundle: .module)
        case .rosePetals: String(localized: "Deep red petals drifting slowly down", bundle: .module)
        case .loveBubbles: String(localized: "Bubbles with hearts inside, floating up", bundle: .module)
        case .lol: String(localized: "Laughing faces bouncing everywhere", bundle: .module)
        case .boom: String(localized: "A comic-book explosion", bundle: .module)
        case .slap: String(localized: "A hand whooshes in and lands with a smack", bundle: .module)
        case .sunshine: String(localized: "Warm light and slow golden rays", bundle: .module)
        case .rain: String(localized: "A quiet grey rain", bundle: .module)
        case .goodNight: String(localized: "Moonrise, stars and a lullaby", bundle: .module)
        case .firedUp: String(localized: "Flames, embers and a roar", bundle: .module)
        case .mindBlown: String(localized: "A head that explodes into sparks", bundle: .module)
        case .autumnLeaves: String(localized: "Gusts of amber leaves tumbling past", bundle: .module)
        case .butterflies: String(localized: "Butterflies fluttering up the screen", bundle: .module)
        case .fireflies: String(localized: "Glowing fireflies waking at dusk", bundle: .module)
        case .lightning: String(localized: "A storm, forked bolts and rolling thunder", bundle: .module)
        case .aurora: String(localized: "Curtains of northern lights rippling", bundle: .module)
        case .highFive: String(localized: "Two hands meet with a clap", bundle: .module)
        case .thankYou: String(localized: "A warm glow and a grateful bow", bundle: .module)
        case .youGotThis: String(localized: "A flex, a fanfare and a cheer", bundle: .module)
        case .birthdayCake: String(localized: "Candles flicker, then blow out in a burst of confetti", bundle: .module)
        case .skyLanterns: String(localized: "Warm glowing lanterns drifting up into a dusk sky", bundle: .module)
        case .redEnvelopes: String(localized: "Lucky red packets and gold sparks tumbling down", bundle: .module)
        case .discoBall: String(localized: "A spinning mirror ball casting sweeping rainbow beams", bundle: .module)
        case .flyingKisses: String(localized: "Lipstick kisses and tiny pink sparks drifting across", bundle: .module)
        case .loveLetter: String(localized: "A sealed envelope glides in and opens into hearts", bundle: .module)
        case .ringSparkle: String(localized: "A dazzling diamond glint with golden light rings", bundle: .module)
        case .ghostBoo: String(localized: "Playful ghosts swooping through misty moonlight", bundle: .module)
        case .popcornPop: String(localized: "Kernels bursting upward into tumbling popcorn", bundle: .module)
        case .makeItRain: String(localized: "Banknotes fluttering down in a shimmering gust", bundle: .module)
        case .sillyHonk: String(localized: "Bouncy comic bursts and goofy rainbow streamers", bundle: .module)
        case .freeze: String(localized: "Icy frost creeping in from the edges with crystalline flakes", bundle: .module)
        case .windGust: String(localized: "Swirling silver wind ribbons rushing past", bundle: .module)
        case .rainbow: String(localized: "Luminous prism bands sweeping across soft mist sparkles", bundle: .module)
        case .cozySteam: String(localized: "Warm rising steam curls and an amber coffee glow", bundle: .module)
        case .sleepyZzz: String(localized: "Soft floating Zzz wisps, clouds and dreamy starlight", bundle: .module)
        case .steamPuff: String(localized: "Red heat haze with twin puffs of steam from both sides", bundle: .module)
        case .oceanWave: String(localized: "Turquoise waves cresting into sparkling sea foam", bundle: .module)
        case .dandelionWishes: String(localized: "Fluffy white seeds lifting off on a gentle breeze", bundle: .module)
        case .luckyClovers: String(localized: "Emerald four-leaf clovers swirling in with gold glints", bundle: .module)
        case .spookyBats: String(localized: "Bats fluttering past a glowing amber harvest moon", bundle: .module)
        case .holidayLights: String(localized: "Twinkling red, green and gold fairy lights with soft snow", bundle: .module)
        case .crystalAura: String(localized: "Concentric violet mystic rings and floating sparks", bundle: .module)
        case .magicWand: String(localized: "A glittering sweep that bursts into stardust", bundle: .module)
        case .ufoBeam: String(localized: "A hovering UFO casting a neon tractor beam", bundle: .module)
        case .comet: String(localized: "A blazing cyan and gold comet streaking across the sky", bundle: .module)
        case .standingOvation: String(localized: "Rhythmic applause waves and rising golden cheers", bundle: .module)
        case .flowerBouquet: String(localized: "Assorted blossoms and petals bursting up together", bundle: .module)
        case .getWellSoon: String(localized: "A soothing mint glow with gentle floating hearts", bundle: .module)
        case .graduationCaps: String(localized: "Mortarboards tossing high with gold confetti", bundle: .module)
        case .cheers: String(localized: "Two mugs clink together in a burst of golden fizz", bundle: .module)
        case .pinata: String(localized: "A swinging piñata bursts open into candy and confetti", bundle: .module)
        case .diwaliLamps: String(localized: "Warm festival lamps glowing with flickering golden sparks", bundle: .module)
        case .fullMoon: String(localized: "A luminous harvest moon rising behind soft night clouds", bundle: .module)
        case .cupidArrow: String(localized: "A golden arrow pierces a heart into a shower of love", bundle: .module)
        case .blush: String(localized: "Soft rosy cheek glows with shy floating hearts", bundle: .module)
        case .redThread: String(localized: "Twin crimson ribbons weave together in a warm spark", bundle: .module)
        case .slowDance: String(localized: "Soft spotlights and starry orbs waltzing in orbit", bundle: .module)
        case .micDrop: String(localized: "A mic drops with a bass shockwave and screen shake", bundle: .module)
        case .chefsKiss: String(localized: "A crisp flourish of golden stars and rosy hearts", bundle: .module)
        case .ninjaVanish: String(localized: "A sudden smoke bomb with silver glints before vanishing", bundle: .module)
        case .redAlert: String(localized: "Sweeping crimson beacon rays, alarm flashes and a siren", bundle: .module)
        case .musicVibe: String(localized: "Neon musical notes floating up with pulsing beat rings", bundle: .module)
        case .zenLotus: String(localized: "A serene lotus blooming over expanding water ripples", bundle: .module)
        case .recharge: String(localized: "Electric green energy charging up to a full-power flash", bundle: .module)
        case .sunsetGlow: String(localized: "Warm coral twilight rays and drifting golden embers", bundle: .module)
        case .jellyfish: String(localized: "Bioluminescent jellyfish pulsing upward with ocean bubbles", bundle: .module)
        case .tropicalBloom: String(localized: "Hibiscus blossoms and palms sweeping in on an island breeze", bundle: .module)
        case .springSprout: String(localized: "A quick rain shower followed by fresh sprouts and sunbeams", bundle: .module)
        case .volcano: String(localized: "Magma embers erupting upward with a deep shaking rumble", bundle: .module)
        case .portal: String(localized: "Swirling violet and cyan rings pulling sparks into a rift", bundle: .module)
        case .phoenix: String(localized: "Fiery wings rising in a blaze of golden embers", bundle: .module)
        case .timeWarp: String(localized: "Golden hourglass sands cascading through silver time rings", bundle: .module)
        case .glitchRain: String(localized: "Vertical emerald digital rain with brief cyan flashes", bundle: .module)
        case .fistBump: String(localized: "Two fists collide in a radial shockwave of sparks", bundle: .module)
        case .rocketLaunch: String(localized: "A rocket rises on a plume of flame and smoke and accelerates away", bundle: .module)
        case .warmBowl: String(localized: "A cozy amber glow with curling steam and floating hearts", bundle: .module)
        case .goldStar: String(localized: "A gleaming gold star stamps in with halo rays and fanfare", bundle: .module)
        case .weddingBells: String(localized: "Golden bells chime in stereo with drifting pearl petals", bundle: .module)
        case .ribbonCut: String(localized: "A crimson ribbon snaps open into a burst of gold confetti", bundle: .module)
        case .pizzaParty: String(localized: "Spinning pizza slices and party streamers bursting out", bundle: .module)
        case .crownRoyalty: String(localized: "A gleaming gold crown descends with halo rays and fanfare", bundle: .module)
        case .loveLock: String(localized: "A golden padlock clicks shut in a shower of hearts", bundle: .module)
        case .cuddleBear: String(localized: "A warm plush bear pulsing gently among clouds and hearts", bundle: .module)
        case .starryKiss: String(localized: "A starry kiss launches a swirling galaxy of rose hearts", bundle: .module)
        case .foreverInfinity: String(localized: "Orbiting rose and gold stardust framing an endless loop", bundle: .module)
        case .drumroll: String(localized: "Rapid snare rolls build to a cymbal flash and confetti", bundle: .module)
        case .levelUp: String(localized: "Neon arcade sparks rising with an 8-bit level-up fanfare", bundle: .module)
        case .facepalm: String(localized: "A comic drop with a wobble shake, sweat drops and stars", bundle: .module)
        case .duckParade: String(localized: "Bouncing ducks marching past in a stream of soap bubbles", bundle: .module)
        case .brainFreeze: String(localized: "Frosty cyan bolts and snowflakes rushing in with a shiver", bundle: .module)
        case .spotlight: String(localized: "Dramatic theater spotlights locking onto center with applause", bundle: .module)
        case .bubbleTea: String(localized: "Warm milk-tea glow with rising tapioca pearls and bubbles", bundle: .module)
        case .campfire: String(localized: "Crackling orange embers rising under a starry night sky", bundle: .module)
        case .solarEclipse: String(localized: "A golden corona flaring around an eclipsed sun", bundle: .module)
        case .sakuraNight: String(localized: "Moonlit bamboo and lantern-lit petals on a cool night breeze", bundle: .module)
        case .coralReef: String(localized: "Tropical fish darting through sunlit turquoise water and bubbles", bundle: .module)
        case .alpineGust: String(localized: "Diagonal mountain snow gusts and silver wind ribbons", bundle: .module)
        case .dragonFlight: String(localized: "An emerald dragon weaving through jade embers and lightning", bundle: .module)
        case .prismBeam: String(localized: "A faceted crystal splitting light into sweeping rainbow beams", bundle: .module)
        case .spellbook: String(localized: "An arcane grimoire lifting violet rings and electric sparks", bundle: .module)
        case .blackHole: String(localized: "A cosmic vortex pulling starlight in before a supernova ring", bundle: .module)
        case .shieldUp: String(localized: "An azure energy shield blooming with protective shockwaves", bundle: .module)
        case .housewarming: String(localized: "A warm hearth glow with chimney smoke and blossoms", bundle: .module)
        case .firstPlace: String(localized: "A gold medal swinging in with halo rays and applause", bundle: .module)
        case .newJourney: String(localized: "A spinning golden compass with sweeping wind ribbons and stars", bundle: .module)
        case .blowCandles: String(localized: "A row of candle flames blown out one by one, each leaving a curl of smoke", bundle: .module)
        case .babyArrival: String(localized: "Pastel balloons rising as tiny footprints patter across", bundle: .module)
        case .paperCranes: String(localized: "Folded paper cranes gliding and see-sawing gently down", bundle: .module)
        case .sunAfterRain: String(localized: "Rain easing to drips as warm sunbeams break through the clouds", bundle: .module)
        case .morningFog: String(localized: "Soft fog rolling in, then thinning to reveal the morning sun", bundle: .module)
        case .genieLamp: String(localized: "A golden lamp pouring out swirling smoke and a burst of wishes", bundle: .module)
        case .lighthouse: String(localized: "A turning lighthouse beam sweeping through the mist", bundle: .module)
        case .umbrella: String(localized: "An umbrella opening as the rain slides off around it", bundle: .module)
        case .puzzlePiece: String(localized: "Two puzzle pieces snapping together with a golden shine", bundle: .module)
        case .kiteFestival: String(localized: "Bright kites swooping on the wind with ribbon streamers", bundle: .module)
        case .promotion: String(localized: "A briefcase rising as a progress bar fills and gold confetti bursts", bundle: .module)
        case .retirement: String(localized: "A line cast into a sunset lake with slow, glinting ripples", bundle: .module)
        case .cheerSquad: String(localized: "A megaphone pulsing with bursts of team-colour confetti", bundle: .module)
        case .firstDay: String(localized: "A backpack bouncing in and spilling pencils and stars", bundle: .module)
        case .goldenTicket: String(localized: "A golden ticket shining in turning rays under falling foil", bundle: .module)
        case .missYou: String(localized: "Two soft lights drifting in from opposite edges and passing close", bundle: .module)
        case .lovebirds: String(localized: "Two doves meeting as their wing trails draw a heart", bundle: .module)
        case .lovePotion: String(localized: "A pink flask bubbling over with rising heart bubbles and steam", bundle: .module)
        case .loveSong: String(localized: "Violin notes curling upward with a trail of little hearts", bundle: .module)
        case .chocolateBox: String(localized: "Foil-wrapped chocolates tumbling into a heart-shaped glow", bundle: .module)
        case .jarOfHearts: String(localized: "Hearts dropping into a jar that glows fuller with each one", bundle: .module)
        case .honeyDrip: String(localized: "Honey dripping slowly from the top edge and catching the light", bundle: .module)
        case .plotTwist: String(localized: "A dramatic punch-in with speed lines and a big !?", bundle: .module)
        case .paperPlanes: String(localized: "Paper planes looping by while one crash-lands in a puff", bundle: .module)
        case .dinoStomp: String(localized: "Three heavy steps that shake the screen and kick up dust", bundle: .module)
        case .bullseye: String(localized: "A dart thunking into the centre with rippling rings and a 100", bundle: .module)
        case .peekaboo: String(localized: "A big monkey covers the screen, then peeks up from below", bundle: .module)
        case .bananaSlip: String(localized: "A peel skidding across with dizzy stars circling overhead", bundle: .module)
        case .frogHop: String(localized: "Frogs hopping between lily pads with splashing rings", bundle: .module)
        case .jackpot: String(localized: "Three reels locking in, then a spill of golden coins", bundle: .module)
        case .rainyWindow: String(localized: "Raindrops running down glass in front of blurry city lights", bundle: .module)
        case .nightOwl: String(localized: "Owl eyes blinking in the dark as moonlit dust drifts", bundle: .module)
        case .stormy: String(localized: "A small personal rain cloud that hovers and grumbles", bundle: .module)
        case .daydream: String(localized: "Thought bubbles drifting up with soft stars and hearts", bundle: .module)
        case .inTheZone: String(localized: "Edges dimming into a calm, focused tunnel", bundle: .module)
        case .slowSunday: String(localized: "Slow window light, a sinking couch and floating dust", bundle: .module)
        case .brewCalm: String(localized: "A teapot pouring as steam curls up in soft spirals", bundle: .module)
        case .thunderstorm: String(localized: "Heavy rain with distant lightning and a rolling rumble", bundle: .module)
        case .goldenFields: String(localized: "Wheat swaying under passing gusts as seeds lift away", bundle: .module)
        case .glowForest: String(localized: "Glowing spores rising and pulsing above the mushrooms", bundle: .module)
        case .beeBuzz: String(localized: "Bees zipping on looping flight paths through glinting pollen", bundle: .module)
        case .whaleSong: String(localized: "A whale gliding through the deep under shafts of light", bundle: .module)
        case .desertHeat: String(localized: "Heat shimmer, drifting sand and a rolling tumbleweed", bundle: .module)
        case .waterfall: String(localized: "Falling water with spray mist and a faint rainbow at the base", bundle: .module)
        case .fairyDust: String(localized: "A swirling glitter trail that settles into sparkles", bundle: .module)
        case .constellation: String(localized: "Stars appearing one by one and linking into a heart", bundle: .module)
        case .planetRings: String(localized: "Rings sweeping round a planet as their dust catches the light", bundle: .module)
        case .unicornDash: String(localized: "A unicorn dashing across on a pastel rainbow trail", bundle: .module)
        case .magicMirror: String(localized: "A mirror rippling like water with a bright sweep of shine", bundle: .module)
        case .levitation: String(localized: "Feathers, bubbles and lights floating weightlessly", bundle: .module)
        case .moonPhases: String(localized: "The moon turning through its phases along a starry arc", bundle: .module)
        case .proudOfYou: String(localized: "A medal rising on warm light with gold confetti and soft clapping", bundle: .module)
        case .carePackage: String(localized: "A box popping open as warm little things float out", bundle: .module)
        case .finishLine: String(localized: "The finish tape snapping with a burst of confetti", bundle: .module)
        case .studyBuddy: String(localized: "Pages flipping up from a stack of books as ideas sparkle", bundle: .module)
        case .summit: String(localized: "A flag planted on the peak, rippling in the wind", bundle: .module)
        case .eventHorizon: String(localized: "Matter spirals into a black hole that bends the light around it", bundle: .module)
        case .rift: String(localized: "A ring of light tears open, swirls and snaps shut", bundle: .module)
        case .explosion: String(localized: "A fuse, a blast that shakes the screen, and fragments flying out", bundle: .module)
        case .fireAndSmoke: String(localized: "Crackling flames that breathe and send smoke drifting up", bundle: .module)
        case .energyShield: String(localized: "A shield appears, its hex tiles ripple out and sparks glance off", bundle: .module)
        case .disintegrate: String(localized: "Everything dissolves into drifting dust from one side to the other", bundle: .module)
        case .grandFinale: String(localized: "Rockets climb and burst together in a final volley", bundle: .module)
        case .tidalWave: String(localized: "A wave swells, breaks across the screen and draws back", bundle: .module)
        case .fireworkBurst: String(localized: "Shells climb on comet trails and break into peonies, rings and willows", bundle: .module)
        case .celebrationBurst: String(localized: "Corner cannons fire confetti and streamers while balloons drift up", bundle: .module)
        case .firecrackerBurst: String(localized: "A rapid chain of bangs climbs the screen in sparks, smoke and red paper", bundle: .module)
        case .redEnvelopeRain: String(localized: "Red envelopes tumble down with gold coins and a festive flash", bundle: .module)
        case .victoryBurst: String(localized: "A trophy springs up before fanning gold rays and a confetti burst", bundle: .module)
        case .heartExplosion: String(localized: "A heart beats twice and bursts into rings of hearts", bundle: .module)
        case .kissBurst: String(localized: "Lips pucker, then kisses fly out trailing little hearts", bundle: .module)
        case .warmHug: String(localized: "Warm arms close in from both sides as soft rings breathe", bundle: .module)
        case .heartbreak: String(localized: "A heart cracks, splits in two and falls as its colour drains", bundle: .module)
        case .loveSupport: String(localized: "Heart hands rise in warm light and send hearts upward", bundle: .module)
        case .laughExplosion: String(localized: "A laughing face bounces in, spraying tears of joy", bundle: .module)
        case .cryingRain: String(localized: "A crying face shivers as big tears stream down into a rain of blue", bundle: .module)
        case .rageBurst: String(localized: "An angry face shakes, heat shimmers and a ring of flame bursts out", bundle: .module)
        case .gratitudeBurst: String(localized: "Praying hands glow in golden rays as motes rise slowly", bundle: .module)
        case .bombExplosion: String(localized: "A fuse burns down to a fireball, a shockwave and billowing smoke", bundle: .module)
        case .impactExplosion: String(localized: "A white flash, a comic burst and shards flying from a double shockwave", bundle: .module)
        case .lightningStrike: String(localized: "A branching bolt strikes twice in flickering flashes", bundle: .module)
        case .infernoBurst: String(localized: "Layered flames rise with embers, smoke and shimmering heat", bundle: .module)
        case .tornadoChaos: String(localized: "A spinning funnel pulls dust and debris into orbit", bundle: .module)
        case .freezeBlast: String(localized: "A frost wave spreads from the edges, crystals form, then shatter", bundle: .module)
        case .meteorImpact: String(localized: "A meteor streaks in on fire and hits with a flash and a debris plume", bundle: .module)
        case .royalCrown: String(localized: "A crown descends in royal rays as gold dust falls", bundle: .module)
        case .moneyRain: String(localized: "Banknotes flip and glide down while coins bounce at the bottom", bundle: .module)
        case .diamondGlory: String(localized: "A diamond turns in with glinting facets and rainbow rays", bundle: .module)
        case .roseGift: String(localized: "A rose rises and settles in a soft glow as petals fall", bundle: .module)
        case .frostExplosion: String(localized: "Ice shards burst from the centre into cold fog and drifting flakes", bundle: .module)
        case .surpriseParty: String(localized: "A quiet room pops into confetti, streamers and party cheers", bundle: .module)
        case .wiltingRose: String(localized: "A rose bows as its last petals drift down in dim light", bundle: .module)
        case .hatTrick: String(localized: "A wand flicks and sparks burst out in a ta-da flourish", bundle: .module)
        case .discoDancer: String(localized: "A mirror-ball spotlight sweeps as a dancer owns the floor", bundle: .module)
        default: ""
        }
    }

    static func category(_ category: EffectCategory) -> String {
        switch category {
        case .celebrate: String(localized: "Celebrate", bundle: .module)
        case .love: String(localized: "Love & Romance", bundle: .module)
        case .fun: String(localized: "Fun", bundle: .module)
        case .mood: String(localized: "Mood", bundle: .module)
        case .nature: String(localized: "Nature & Seasons", bundle: .module)
        case .magic: String(localized: "Magic", bundle: .module)
        case .support: String(localized: "Support", bundle: .module)
        }
    }

    /// Semantic halo tint for an effect's soft radial background glow.
    static func tone(_ effect: EffectID) -> FeatureIconTone {
        switch effect {
        case .firecrackers, .firedUp, .boom, .sunshine: return .orange
        case .balloons, .heart, .heartRain, .heartbeat, .rosePetals, .loveBubbles, .cherryBlossom: return .rose
        case .celebration, .champagne, .goldenRain, .victory, .starShower: return .amber
        case .fireworks, .aurora, .goodNight, .sparkles: return .violet
        case .snow, .rain, .lightning: return .blue
        case .autumnLeaves, .butterflies, .fireflies: return .green
        default:
            switch EffectCatalog.descriptor(effect)?.category {
            case .celebrate: return .amber
            case .love: return .rose
            case .fun: return .orange
            case .mood: return .blue
            case .nature: return .green
            case .magic: return .violet
            case .support, .none: return .teal
            }
        }
    }

    static func symbol(_ category: EffectCategory) -> String {
        switch category {
        case .celebrate: "party.popper"
        case .love: "heart"
        case .fun: "face.smiling"
        case .mood: "cloud.sun"
        case .nature: "leaf"
        case .magic: "wand.and.stars"
        case .support: "hands.sparkles"
        }
    }

    static func collection(_ collection: EffectCollection) -> String {
        switch collection.id {
        case "birthday": String(localized: "Birthday", bundle: .module)
        case "congratulations": String(localized: "Congratulations", bundle: .module)
        case "romance": String(localized: "Romance", bundle: .module)
        case "friendship": String(localized: "Friendship", bundle: .module)
        case "good_morning": String(localized: "Good Morning", bundle: .module)
        case "good_night": String(localized: "Good Night", bundle: .module)
        case "new_year": String(localized: "Lunar New Year", bundle: .module)
        case "winter": String(localized: "Winter Holidays", bundle: .module)
        case "valentines": String(localized: "Valentine's Day", bundle: .module)
        case "hangout": String(localized: "Hangout", bundle: .module)
        case "hype": String(localized: "Hype & Launch", bundle: .module)
        case "chill": String(localized: "Chill & Reset", bundle: .module)
        case "festivals": String(localized: "Festivals", bundle: .module)
        case "gaming": String(localized: "Gaming & Wins", bundle: .module)
        case "cozy": String(localized: "Cozy & Treats", bundle: .module)
        case "cosmos": String(localized: "Cosmos & Myth", bundle: .module)
        case "milestones": String(localized: "Milestones", bundle: .module)
        default: collection.id
        }
    }

    /// Offered effects whose name, description, category or wire name contains `query` (case and accents ignored).
    static func search(_ query: String) -> [EffectID] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return EffectCatalog.offered.compactMap(EffectCatalog.descriptor).filter { descriptor in
            [name(descriptor.id), summary(descriptor.id), category(descriptor.category), descriptor.id.rawValue.replacingOccurrences(of: "_", with: " "),
             descriptor.emoji]
                .contains { $0.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }.map(\.id)
    }

    static func intensity(_ intensity: HaloDomain.EffectIntensity) -> String {
        switch intensity {
        case .subtle: String(localized: "Subtle", bundle: .module)
        case .normal: String(localized: "Normal", bundle: .module)
        case .epic: String(localized: "Epic", bundle: .module)
        }
    }
}

extension HaloDomain.EffectIntensity {
    var player: EffectPlayer.Intensity {
        switch self {
        case .subtle: .subtle
        case .normal: .normal
        case .epic: .epic
        }
    }
}

/// Plays one resolved effect with the reader's sensory settings (sound, haptics, volume, strength, detail, quality, each
/// independent). Reduce Motion (the system's, or the reader's "Reduce effect motion") is handled by the engine: the effect
/// shows as a still of its identity moment, with any message formed, dissolving in and out, with its sound and haptics.
struct EffectShow: View {
    let request: EffectRequest
    let preferences: PreferencesStore?
    /// Full-screen shows answer touches when the effect declares interactions; inline ones never take the emblem's taps.
    var interactive = false
    let onFinished: () -> Void

    var body: some View {
        if let recipeJSON = request.recipe, let data = recipeJSON.data(using: .utf8) {
            // ADR-0013: a custom shared recipe plays whole or not at all (its fallback when it can't).
            HaloEmojiRecipePlayerView(recipe: data, request: request,
                                      preferences: preferences?.effectSensory ?? EffectSensoryPreferences(), onFinished: onFinished)
                .id(request.id)
        } else {
            // The Halo Emoji v1.0 catalogue in Schema 5, and every older effect as it was sent. The message's seed and
            // variation version make it the same take on every device and every replay (halo-emoji ADR-0031).
            EffectPlayer(effect: request.effect.rawValue, seed: request.seed, variation: request.variation,
                         intensity: request.intensity.player, message: request.message,
                         preferences: preferences?.effectSensory ?? EffectSensoryPreferences(),
                         interactive: interactive, library: .haloEmojiWithArchive, onFinished: onFinished)
                .id(request.id)
        }
    }
}

extension PreferencesStore {
    /// The reader's effect settings in the engine's terms.
    var effectSensory: EffectSensoryPreferences {
        EffectSensoryPreferences(sound: effectSound, haptics: effectHaptics, reduceMotion: effectReduceMotion, volume: effectVolume,
                                 hapticIntensity: effectHapticIntensity,
                                 visual: EffectSensoryPreferences.VisualLevel(rawValue: effectVisualLevel.rawValue) ?? .full,
                                 efficientQuality: effectEfficientQuality)
    }
}

/// A text-free floating effect emoji in the timeline: the effect's emoji over a soft semantic radial
/// background glow with no bubble, text, play icon, or outer stroke ring. Tapping plays (or stops) the effect; when the
/// effect carries an optional message (`root.text`), the message forms out of the effect's elements on screen instead of
/// showing as a chat bubble. Someone else's effect offers an icon-only Liquid Glass **Send back** button beside it.
struct EffectCardView: View {
    let root: EffectModule.Root
    let request: EffectRequest?
    let model: TimelineInteractiveModel?
    let preferences: PreferencesStore?
    let isOwn: Bool
    let sendBack: (() -> Void)?
    let replay: () -> Void
    @State private var replayTapCount = 0
    @State private var sentBack = false
    @ScaledMetric(relativeTo: .title) private var emblemSize: CGFloat = 70
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(root: EffectModule.Root, request: EffectRequest? = nil, model: TimelineInteractiveModel? = nil, preferences: PreferencesStore? = nil,
         isOwn: Bool = true, sendBack: (() -> Void)? = nil, replay: @escaping () -> Void) {
        self.root = root
        self.request = request
        self.model = model
        self.preferences = preferences
        self.isOwn = isOwn
        self.sendBack = sendBack
        self.replay = replay
    }

    private var isPlaying: Bool { request.map { model?.effects.isPlaying($0.id) ?? false } ?? false }
    private var dark: Bool { colorScheme == .dark }
    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var haloTone: FeatureIconTone { EffectText.tone(root.effect) }
    /// A custom recipe's own emoji and name (read, never trusted, from the recipe), else the catalogue's.
    private var custom: (emoji: String?, name: String?)? { root.recipe.map(CustomEffect.summary(ofRecipe:)) }
    private var emoji: String { custom?.emoji ?? EffectText.emoji(root.effect) }
    private var name: String { custom?.name ?? EffectText.name(root.effect) }
    private var accentInk: Color { haloTone.foregroundColor(dark: dark, highContrast: contrast == .increased) }

    var body: some View {
        HStack(alignment: .center, spacing: HaloSpacing.s) {
            emblemButton
            if let sendBack {
                sendBackButton(action: sendBack)
            }
        }
    }

    private var emblemButton: some View {
        let baseScale: CGFloat = dynamicTypeSize.isAccessibilitySize ? 1.0 : 1.32
        let activeScale: CGFloat = (isPlaying && !reduceMotion) ? baseScale * 1.08 : baseScale
        return Button {
            replayTapCount += 1
            replay()
        } label: {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                accentInk.opacity(dark ? 0.34 : 0.22),
                                accentInk.opacity(0),
                            ],
                            center: .center,
                            startRadius: 4,
                            endRadius: emblemSize * 0.52
                        )
                    )
                    .accessibilityHidden(true)

                Text(emoji)
                    .font(.largeTitle)
                    .scaleEffect(activeScale)
                    .shadow(color: HaloColor.mediaBackdrop.opacity(dark ? 0.38 : 0.14), radius: 5, y: 3)
                    .accessibilityHidden(true)
            }
            .frame(width: emblemSize, height: emblemSize)
            .contentShape(Circle())
            .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: isPlaying)
        }
        .buttonStyle(ScrollFriendlyTapButtonStyle())
        .overlay {
            if let request, let model, let inline = model.effects.playingInline[request.id] {
                EffectShow(request: inline, preferences: preferences) { model.finished(inline) }
                    .padding(-HaloSpacing.s)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: replayTapCount)
        .accessibilityLabel([name, root.text].compactMap(\.self).joined(separator: ", "))
        .accessibilityHint(isPlaying ? String(localized: "Stops the effect", bundle: .module) : String(localized: "Plays the effect again", bundle: .module))
        .accessibilityIdentifier("effect-card")
    }

    private func sendBackButton(action: @escaping () -> Void) -> some View {
        Button {
            sentBack = true
            action()
        } label: {
            Image(systemName: "arrowshape.turn.up.left")
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(sentBack ? HaloColor.textSecondary : HaloColor.textPrimary)
                .frame(width: 34, height: 34)
                .haloGlass(in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(
                            HaloColor.textSecondary.opacity(contrast == .increased ? 0.5 : (dark ? 0.22 : 0.12)),
                            lineWidth: contrast == .increased ? 1 : 0.75
                        )
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Circle())
        }
        .buttonStyle(ScrollFriendlyTapButtonStyle())
        .disabled(sentBack)
        .opacity(sentBack ? 0.5 : 1)
        .accessibilityLabel(String(localized: "Send back", bundle: .module))
        .accessibilityHint(String(localized: "Sends the same effect back", bundle: .module))
        .accessibilityIdentifier("effect-send-back")
    }
}

/// Plays the room's current full-screen effect over the timeline.
struct EffectsOverlay: View {
    let model: TimelineInteractiveModel
    let preferences: PreferencesStore?

    var body: some View {
        if let playing = model.playing {
            EffectShow(request: playing, preferences: preferences, interactive: true) { model.finished(playing) }
                .ignoresSafeArea()
        }
    }
}
#endif
