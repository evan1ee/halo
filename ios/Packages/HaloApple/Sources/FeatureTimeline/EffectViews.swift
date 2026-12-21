#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFX
import HaloFoundation
import SwiftUI

/// Names and labels of effects for people (the wire names are `EffectID`s, the fallback text is English).
enum EffectText {
    static func emoji(_ effect: EffectID) -> String { EffectCatalog.descriptor(effect)?.emoji ?? "✨" }  // l10n:exempt: emoji

    static func name(_ effect: EffectID) -> String {
        switch effect {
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
        case .mindBlown: String(localized: "Mind Blown", bundle: .module)
        case .gratitudeBurst: String(localized: "Gratitude", bundle: .module)
        case .bombExplosion: String(localized: "Bomb Explosion", bundle: .module)
        case .emojiFight: String(localized: "Emoji Fight", bundle: .module)
        case .lightningStrike: String(localized: "Lightning Strike", bundle: .module)
        case .infernoBurst: String(localized: "Inferno", bundle: .module)
        case .tidalWave: String(localized: "Tidal Wave", bundle: .module)
        case .fireAndIceFight: String(localized: "Fire vs Ice", bundle: .module)
        case .tornadoChaos: String(localized: "Tornado", bundle: .module)
        case .meteorImpact: String(localized: "Meteor Impact", bundle: .module)
        case .energyShield: String(localized: "Energy Shield", bundle: .module)
        case .frostExplosion: String(localized: "Frost Explosion", bundle: .module)
        case .rocketLaunch: String(localized: "Rocket Launch", bundle: .module)
        case .royalCrown: String(localized: "Royal Crown", bundle: .module)
        case .moneyRain: String(localized: "Money Rain", bundle: .module)
        case .diamondGlory: String(localized: "Diamond Glory", bundle: .module)
        case .roseGift: String(localized: "Rose Gift", bundle: .module)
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
        case .mindBlown: String(localized: "A head that explodes into sparks", bundle: .module)
        case .gratitudeBurst: String(localized: "Praying hands glow in golden rays as motes rise slowly", bundle: .module)
        case .bombExplosion: String(localized: "A fuse burns down to a fireball, a shockwave and billowing smoke", bundle: .module)
        case .emojiFight: String(localized: "Two angry faces charge into a cartoon brawl of dust, fists and stars", bundle: .module)
        case .lightningStrike: String(localized: "A branching bolt strikes twice in flickering flashes", bundle: .module)
        case .infernoBurst: String(localized: "Layered flames rise with embers, smoke and shimmering heat", bundle: .module)
        case .tidalWave: String(localized: "A wave swells, breaks across the screen and draws back", bundle: .module)
        case .fireAndIceFight: String(localized: "Fire and Ice clash in an elemental battle with flames, frost lightning, and steam", bundle: .module)
        case .tornadoChaos: String(localized: "A spinning funnel pulls dust and debris into orbit", bundle: .module)
        case .meteorImpact: String(localized: "A meteor streaks in on fire and hits with a flash and a debris plume", bundle: .module)
        case .energyShield: String(localized: "A shield appears, its hex tiles ripple out and sparks glance off", bundle: .module)
        case .frostExplosion: String(localized: "Ice shards burst from the centre into cold fog and drifting flakes", bundle: .module)
        case .rocketLaunch: String(localized: "A rocket rises on a plume of flame and smoke and accelerates away", bundle: .module)
        case .royalCrown: String(localized: "A crown descends in royal rays as gold dust falls", bundle: .module)
        case .moneyRain: String(localized: "Banknotes flip and glide down while coins bounce at the bottom", bundle: .module)
        case .diamondGlory: String(localized: "A diamond turns in with glinting facets and rainbow rays", bundle: .module)
        case .roseGift: String(localized: "A rose rises and settles in a soft glow as petals fall", bundle: .module)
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
        collection.id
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
            // The Halo Emoji v1.0 catalogue in Schema 5 (ADR-0034). The message's seed and
            // variation version make it the same take on every device and every replay (halo-emoji ADR-0031).
            EffectPlayer(effect: request.effect.rawValue, seed: request.seed, variation: request.variation,
                         intensity: request.intensity.player, message: request.message,
                         preferences: preferences?.effectSensory ?? EffectSensoryPreferences(),
                         interactive: interactive, library: .haloEmoji, onFinished: onFinished)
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
