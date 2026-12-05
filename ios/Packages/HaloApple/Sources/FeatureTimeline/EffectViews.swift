#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Names and labels of effects for people (the wire names are `EffectID`s, the fallback text is English, D129).
enum EffectText {
    static func emoji(_ effect: EffectID) -> String { EffectCatalog.descriptor(effect)?.emoji ?? "✨" }  // l10n:exempt: emoji

    static func name(_ effect: EffectID) -> String {
        switch effect {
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
        default: String(localized: "Effect", bundle: .module)
        }
    }

    /// One line on what the effect does, for the picker and search.
    static func summary(_ effect: EffectID) -> String {
        switch effect {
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
        default: collection.id
        }
    }

    /// Effects whose name, description, category or wire name contains `query` (case and accents ignored).
    static func search(_ query: String) -> [EffectID] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return EffectCatalog.all.filter { descriptor in
            [name(descriptor.id), summary(descriptor.id), category(descriptor.category), descriptor.id.rawValue.replacingOccurrences(of: "_", with: " "),
             descriptor.emoji]
                .contains { $0.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }.map(\.id)
    }

    static func intensity(_ intensity: EffectIntensity) -> String {
        switch intensity {
        case .subtle: String(localized: "Subtle", bundle: .module)
        case .normal: String(localized: "Normal", bundle: .module)
        case .epic: String(localized: "Epic", bundle: .module)
        }
    }
}

extension EffectIntensity {
    /// The engine's matching level.
    var player: EffectPlayer.Intensity {
        switch self {
        case .subtle: .subtle
        case .normal: .normal
        case .epic: .epic
        }
    }
}

/// Plays one resolved effect with the reader's sound and haptics settings (D158). With Reduce Motion, particles don't run
/// (IMQ-7); if the effect carries an optional message, a calm non-moving overlay shows it briefly before finishing.
struct EffectShow: View {
    let request: EffectRequest
    let preferences: PreferencesStore?
    let onFinished: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            if let message = request.message, !message.isEmpty {
                ZStack {
                    HaloColor.mediaOverlayBackground
                    Text(message)
                        .font(HaloTypography.title)
                        .foregroundStyle(HaloColor.mediaOverlayForeground)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, HaloSpacing.xl)
                }
                .allowsHitTesting(false)
                .task(id: request.id) {
                    try? await Task.sleep(for: .seconds(2.4))
                    onFinished()
                }
            } else {
                Color.clear.allowsHitTesting(false).task { onFinished() }
            }
        } else {
            EffectPlayer(effect: request.effect.rawValue, seed: request.seed, intensity: request.intensity.player,
                         message: request.message, sound: preferences?.effectSound ?? true,
                         haptics: preferences?.effectHaptics ?? true, onFinished: onFinished)
                .id(request.id)
        }
    }
}

/// A text-free floating effect emoji in the timeline (EFFECTS_ENGINE §5): the effect's emoji over a soft semantic radial
/// background glow with no bubble, text, play icon, or outer stroke ring. Tapping plays (or stops) the effect; when the
/// effect carries an optional message (`root.text`), the message forms out of the effect's elements on screen instead of
/// showing as a chat bubble. Someone else's effect offers an icon-only Liquid Glass **Send back** button beside it (D159).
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

                Text(EffectText.emoji(root.effect))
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
        .accessibilityLabel([EffectText.name(root.effect), root.text].compactMap(\.self).joined(separator: ", "))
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

/// Plays the room's current full-screen effect over the timeline (D157, D158).
struct EffectsOverlay: View {
    let model: TimelineInteractiveModel
    let preferences: PreferencesStore?

    var body: some View {
        if let playing = model.playing {
            EffectShow(request: playing, preferences: preferences) { model.finished(playing) }
                .ignoresSafeArea()
        }
    }
}
#endif
