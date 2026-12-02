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
        default: String(localized: "Effect", bundle: .module)
        }
    }

    static func category(_ category: EffectCategory) -> String {
        switch category {
        case .celebrate: String(localized: "Celebrate", bundle: .module)
        case .love: String(localized: "Love & Care", bundle: .module)
        case .nature: String(localized: "Sky & Seasons", bundle: .module)
        }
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

/// Plays one resolved effect with the reader's sound and haptics settings (D158); nothing with Reduce Motion (IMQ-7).
struct EffectShow: View {
    let request: EffectRequest
    let preferences: PreferencesStore?
    let onFinished: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            Color.clear.allowsHitTesting(false).task { onFinished() }
        } else {
            EffectPlayer(effect: request.effect.rawValue, seed: request.seed, intensity: request.intensity.player,
                         sound: preferences?.effectSound ?? true, haptics: preferences?.effectHaptics ?? true, onFinished: onFinished)
                .id(request.id)
        }
    }
}

/// An effect's emoji and sentence (M23-4); an inline effect plays over the card itself (D158). A tap plays it again, or
/// stops it while it plays.
struct EffectCardView: View {
    let root: EffectModule.Root
    let request: EffectRequest?
    let model: TimelineInteractiveModel?
    let preferences: PreferencesStore?
    let replay: () -> Void
    @State private var replayTapCount = 0
    @ScaledMetric(relativeTo: .title2) private var badgeSize: CGFloat = 48

    init(root: EffectModule.Root, request: EffectRequest? = nil, model: TimelineInteractiveModel? = nil, preferences: PreferencesStore? = nil,
         replay: @escaping () -> Void) {
        self.root = root
        self.request = request
        self.model = model
        self.preferences = preferences
        self.replay = replay
    }

    private var isPlaying: Bool { request.map { model?.effects.isPlaying($0.id) ?? false } ?? false }

    var body: some View {
        Button {
            replayTapCount += 1
            replay()
        } label: {
            HStack(spacing: HaloSpacing.m) {
                Text(EffectText.emoji(root.effect))
                    .font(.title)
                    .frame(width: badgeSize, height: badgeSize)
                    .background(HaloColor.bgPrimary.opacity(0.65), in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(EffectText.name(root.effect))
                        .font(HaloTypography.headline)
                        .foregroundStyle(HaloColor.textPrimary)
                    if let text = root.text {
                        Text(text)
                            .font(HaloTypography.body)
                            .foregroundStyle(HaloColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: HaloSpacing.xs) {
                        Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                            .font(.caption2)
                            .foregroundStyle(HaloColor.accent)
                            .accessibilityHidden(true)
                        Text(isPlaying ? String(localized: "Tap to stop", bundle: .module) : String(localized: "Tap to play again", bundle: .module))
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textSecondary)
                    }
                    .padding(.top, HaloSpacing.xxs)
                }
            }
            .contentShape(.rect)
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
