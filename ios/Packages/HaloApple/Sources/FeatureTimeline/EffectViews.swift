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
/// stops it while it plays. Someone else's effect offers **Send back** (D159): the same effect, sent at once as a new message.
struct EffectCardView: View {
    let root: EffectModule.Root
    let request: EffectRequest?
    let model: TimelineInteractiveModel?
    let preferences: PreferencesStore?
    let sendBack: (() -> Void)?
    let replay: () -> Void
    @State private var replayTapCount = 0
    @State private var sentBack = false
    @ScaledMetric(relativeTo: .title2) private var badgeSize: CGFloat = 48

    init(root: EffectModule.Root, request: EffectRequest? = nil, model: TimelineInteractiveModel? = nil, preferences: PreferencesStore? = nil,
         sendBack: (() -> Void)? = nil, replay: @escaping () -> Void) {
        self.root = root
        self.request = request
        self.model = model
        self.preferences = preferences
        self.sendBack = sendBack
        self.replay = replay
    }

    private var isPlaying: Bool { request.map { model?.effects.isPlaying($0.id) ?? false } ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            card
            if let sendBack {
                Button {
                    sentBack = true
                    sendBack()
                } label: {
                    Label(String(localized: "Send back", bundle: .module), systemImage: "arrowshape.turn.up.left")
                        .font(HaloTypography.meta.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .tint(HaloColor.accent)
                .disabled(sentBack)
                .accessibilityHint(String(localized: "Sends the same effect back", bundle: .module))
                .accessibilityIdentifier("effect-send-back")
            }
        }
    }

    private var card: some View {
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
