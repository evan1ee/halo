import Foundation
import HaloFoundation

/// The form a custom Halo Emoji is made with: one character, how it moves, the particles and light around it, and the
/// sound and haptic on its beat. `recipe(…)` writes it as a Schema 5 recipe in halo-emoji's own vocabulary; it never adds
/// a construct of its own, so the same engine (and its validator) plays it everywhere.
public struct CustomEffectDesign: Codable, Sendable, Equatable {
    public enum Entrance: String, CaseIterable, Codable, Sendable { case pop, bounce, fade }

    public enum Motion: String, CaseIterable, Codable, Sendable { case still, bounce, spin, wiggle, float }

    public enum Mood: String, CaseIterable, Codable, Sendable {
        case joy, excited, laughing, loving, cool, proud, surprised, playful

        public var capability: String {
            switch self {
            case .joy: "expression.happy.joy"
            case .excited: "expression.happy.excited"
            case .laughing: "expression.happy.laughing"
            case .loving: "expression.love.loving"
            case .cool: "expression.confidence.cool"
            case .proud: "expression.confidence.proud"
            case .surprised: "expression.surprise.amazed"
            case .playful: "expression.mischief.playful"
            }
        }
    }

    public enum Particle: String, CaseIterable, Codable, Sendable {
        case confetti, sparkles, glow, sparks, flames, lightning, shockwave, flash

        public var capability: String {
            switch self {
            case .confetti: "fx.celebration.confetti"
            case .sparkles: "fx.magic.sparkles"
            case .glow: "fx.light.glow"
            case .sparks: "fx.impact.sparks"
            case .flames: "fx.fire.flames"
            case .lightning: "fx.energy.lightning"
            case .shockwave: "fx.impact.shockwave"
            case .flash: "fx.impact.flash"
            }
        }
    }

    /// Sounds from the capability registry (`audio.sound.<raw value>`).
    public enum Sound: String, CaseIterable, Codable, Sendable {
        case pop, chime, shimmer, sparklePing, fanfare, applause, heartbeat, kissPop, boom, zap, boing, gong, harp, windChime
    }

    public enum Haptic: String, CaseIterable, Codable, Sendable { case tap, impact, pulse, rumble, swell }

    public enum Length: String, CaseIterable, Codable, Sendable {
        case short, normal, long

        /// Seconds; recipes may not run past 5 s.
        public var seconds: Double {
            switch self {
            case .short: 2.0
            case .normal: 2.8
            case .long: 4.0
            }
        }
    }

    public var emoji: String
    public var name: String
    public var entrance: Entrance
    public var motion: Motion
    public var mood: Mood?
    /// In the order they start.
    public var particles: [Particle]
    /// Two `#rrggbb` colours for the particles and light.
    public var colors: [String]
    /// 0.2...1: how strong the particles and light are.
    public var strength: Double
    public var sound: Sound?
    public var haptic: Haptic?
    public var length: Length

    public init(emoji: String = "🤩", name: String = "", entrance: Entrance = .pop, motion: Motion = .bounce, mood: Mood? = nil,
                particles: [Particle] = [.sparkles, .glow], colors: [String] = ["#ffd54f", "#ff6b9d"], strength: Double = 0.85,
                sound: Sound? = .sparklePing, haptic: Haptic? = .tap, length: Length = .normal) {
        self.emoji = emoji
        self.name = name
        self.entrance = entrance
        self.motion = motion
        self.mood = mood
        self.particles = particles
        self.colors = colors
        self.strength = strength
        self.sound = sound
        self.haptic = haptic
        self.length = length
    }

    public enum Problem: Sendable, Equatable { case emoji, name, colors, nothingToPlay }

    /// What stops the design from being saved, in form order; empty when it can be.
    public var problems: [Problem] {
        var problems: [Problem] = []
        if !CustomEffect.isSingleEmoji(emoji) { problems.append(.emoji) }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.count > CustomEffect.maximumNameLength { problems.append(.name) }
        if colors.count != 2 || !colors.allSatisfy(Self.isHexColor) { problems.append(.colors) }
        if motion == .still, particles.isEmpty, mood == nil { problems.append(.nothingToPlay) }
        return problems
    }

    static func isHexColor(_ text: String) -> Bool {
        text.count == 7 && text.first == "#" && text.dropFirst().allSatisfy(\.isHexDigit)
    }

    // MARK: Recipe

    /// The design as Schema 5 recipe JSON (sorted keys, so the same design always writes the same bytes).
    public func recipe(id: EffectID, revision: Int, creatorID: String) throws(HaloError) -> String {
        guard problems.isEmpty else { throw .invalidInput("EFFECT_DESIGN") }
        let length = length.seconds
        let strength = min(max(strength, 0.2), 1)
        let beat = entrance == .fade ? 0.45 : 0.3
        var capabilities = ["emoji.character"]

        let keyframes = Self.keyframes(motion, length: length)
        if !keyframes.isEmpty { capabilities.append("emoji.keyframes") }
        let character = Recipe.Character(
            id: "hero", role: "lead", emoji: emoji, at: [0.5, 0.55], scale: 1.25, zIndex: 2, start: 0, duration: length,
            enter: .init(style: entrance.rawValue, duration: 0.25), exit: .init(style: "fade", duration: 0.4),
            keyframes: keyframes.isEmpty ? nil : keyframes)

        var expressions: [Recipe.Expression]?
        if let mood {
            capabilities.append(mood.capability)
            expressions = [.init(character: "hero", expression: mood.capability, start: beat + 0.1, duration: length - beat - 0.6,
                                 intensity: 0.85)]
        }

        var fx: [Recipe.FX] = []
        for (index, particle) in particles.enumerated() {
            if !capabilities.contains(particle.capability) { capabilities.append(particle.capability) }
            let start = Self.round(beat + Double(index) * 0.12)
            fx.append(.init(fx: particle.capability, at: .init(character: "hero"), start: start,
                            duration: Self.round(min(length - start - 0.3, 2.2)), intensity: Self.round(strength),
                            scale: particle == .glow ? 1.35 : 1.15, colors: colors.map { $0.lowercased() }))
        }

        var audio: Recipe.Audio?
        if let sound {
            capabilities += ["audio.tracks", "audio.sound.\(sound.rawValue)"]
            audio = .init(tracks: [.init(role: "impact", events: [.init(t: beat, sound: sound.rawValue, gain: 0.9)])])
        }

        var haptics: Recipe.Haptics?
        if let haptic {
            capabilities.append("haptic.\(haptic.rawValue)")
            let event: Recipe.HapticEvent
            switch haptic {
            case .tap: event = .init(t: beat, kind: "tap", intensity: 0.7)
            case .impact:
                capabilities.append("haptic.style.medium")
                event = .init(t: beat, kind: "impact", style: "medium", intensity: 0.9)
            case .pulse: event = .init(t: beat, kind: "pulse", intensity: 0.65, duration: 0.35)
            case .rumble: event = .init(t: beat, kind: "rumble", intensity: 0.6, duration: 0.6)
            case .swell: event = .init(t: beat, kind: "swell", intensity: 0.7, duration: 0.8)
            }
            haptics = .init(tracks: [.init(events: [event])])
        }

        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let recipe = Recipe(
            id: id.rawValue,
            meta: .init(name: trimmed, summary: "Made in Halo", category: "custom", tags: ["custom"], revision: revision,  // l10n:exempt: recipe metadata
                        origin: "human", author: .init(kind: "creator", id: creatorID), sharing: .init(permission: "recipient-only")),
            requires: .init(registry: Self.registry, capabilities: capabilities, audio: "preferred", haptics: "preferred", fallback: "none"),
            characters: [character], expressions: expressions, fx: fx.isEmpty ? nil : fx, audio: audio, haptics: haptics)
        return try Self.encode(recipe)
    }

    /// The capability registry the recipe names (halo-emoji 0.4.0 ships registry 20).
    static let registry = 20

    static func keyframes(_ motion: Motion, length: Double) -> [Recipe.Keyframe] {
        switch motion {
        case .still: []
        case .bounce: [
            .init(t: 0.3, scaleX: 1.25, scaleY: 0.82, ease: "easeIn"),
            .init(t: 0.45, scaleX: 0.9, scaleY: 1.2, ease: "outBack"),
            .init(t: 0.9, scaleX: 1, scaleY: 1, ease: "easeInOut"),
        ]
        case .spin: [
            .init(t: 0.35, rotation: 0, ease: "easeIn"),
            .init(t: 1.1, rotation: 6.283, ease: "easeInOut"),
        ]
        case .wiggle: [
            .init(t: 0.35, rotation: -0.25, ease: "easeInOut"),
            .init(t: 0.6, rotation: 0.25, ease: "easeInOut"),
            .init(t: 0.85, rotation: -0.18, ease: "easeInOut"),
            .init(t: 1.1, rotation: 0, ease: "easeOut"),
        ]
        case .float: [
            .init(t: 0.4, at: [0.5, 0.5], ease: "easeInOut"),
            .init(t: round(length * 0.55), at: [0.5, 0.42], ease: "easeInOut"),
        ]
        }
    }

    static func round(_ value: Double) -> Double { (value * 100).rounded() / 100 }

    static func encode(_ value: some Encodable) throws(HaloError) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value), let json = String(data: data, encoding: .utf8) else {
            throw .internal(code: "EFFECT_RECIPE_ENCODE")
        }
        return json
    }

    /// The Schema 5 shapes the form writes: a subset of halo-emoji's `spec/recipe/v5/recipe.schema.json`.
    struct Recipe: Encodable {
        let format = "halo-emoji.recipe"
        let schema = 5
        let id: String
        let meta: Meta
        let requires: Requires
        let characters: [Character]
        let expressions: [Expression]?
        let fx: [FX]?
        let audio: Audio?
        let haptics: Haptics?

        struct Meta: Encodable {
            let name, summary, category: String
            let tags: [String]
            let revision: Int
            let origin: String
            let author: Author
            let sharing: Sharing
        }

        struct Author: Encodable { let kind, id: String }
        struct Sharing: Encodable { let permission: String }

        struct Requires: Encodable {
            let registry: Int
            let capabilities: [String]
            let audio, haptics, fallback: String
        }

        struct Character: Encodable {
            let id, role, emoji: String
            let at: [Double]
            let scale: Double
            let zIndex: Int
            let start, duration: Double
            let enter, exit: Transition
            let keyframes: [Keyframe]?
        }

        struct Transition: Encodable { let style: String; let duration: Double }

        struct Keyframe: Encodable {
            var t: Double
            var at: [Double]?
            var scaleX: Double?
            var scaleY: Double?
            var rotation: Double?
            var ease: String

            init(t: Double, at: [Double]? = nil, scaleX: Double? = nil, scaleY: Double? = nil, rotation: Double? = nil, ease: String) {
                self.t = t
                self.at = at
                self.scaleX = scaleX
                self.scaleY = scaleY
                self.rotation = rotation
                self.ease = ease
            }
        }

        struct Expression: Encodable {
            let character, expression: String
            let start, duration, intensity: Double
        }

        struct FX: Encodable {
            let fx: String
            let at: Anchor
            let start, duration, intensity, scale: Double
            let colors: [String]
        }

        struct Anchor: Encodable { let character: String }

        struct Audio: Encodable { let tracks: [Track] }
        struct Track: Encodable { let role: String; let events: [AudioEvent] }
        struct AudioEvent: Encodable { let t: Double; let sound: String; let gain: Double }

        struct Haptics: Encodable { let tracks: [HapticTrack] }
        struct HapticTrack: Encodable { let events: [HapticEvent] }

        struct HapticEvent: Encodable {
            var t: Double
            var kind: String
            var style: String?
            var intensity: Double
            var duration: Double?

            init(t: Double, kind: String, style: String? = nil, intensity: Double, duration: Double? = nil) {
                self.t = t
                self.kind = kind
                self.style = style
                self.intensity = intensity
                self.duration = duration
            }
        }
    }
}

/// EffectScript written by hand: the person's own Schema 5 JSON, kept as written except for the fields Halo owns.
public enum CustomEffectScript {
    /// `json` with `id`, `meta.revision`, `meta.author` and `meta.sharing` set (ADR-0018 W2), and its emoji and name.
    /// Throws `.invalidInput` when it is not a JSON object with a single-emoji first character and a name, or is over
    /// the 32 KB wire limit. Whether it plays is the engine's call (`HaloFXEngine.validate`), made before saving.
    public static func normalized(_ json: String, id: EffectID, revision: Int, creatorID: String) throws(HaloError)
        -> (recipe: String, emoji: String, name: String) {
        guard var object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else {
            throw .invalidInput("EFFECT_SCRIPT_JSON")
        }
        var meta = object["meta"] as? [String: Any] ?? [:]
        guard let rawName = meta["name"] as? String, !rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw .invalidInput("EFFECT_SCRIPT_NAME")
        }
        guard let emoji = ((object["characters"] as? [[String: Any]])?.first?["emoji"] as? String), CustomEffect.isSingleEmoji(emoji) else {
            throw .invalidInput("EFFECT_SCRIPT_EMOJI")
        }
        object["id"] = id.rawValue
        meta["revision"] = revision
        meta["author"] = ["kind": "creator", "id": creatorID]
        if meta["sharing"] == nil { meta["sharing"] = ["permission": "recipient-only"] }
        object["meta"] = meta
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]),
              let recipe = String(data: data, encoding: .utf8) else { throw .invalidInput("EFFECT_SCRIPT_JSON") }
        guard recipe.utf8.count <= EffectModule.maximumRecipeBytes else { throw .invalidInput("EFFECT_RECIPE") }
        let name = String(rawName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CustomEffect.maximumNameLength))
        return (recipe, emoji, name)
    }

    /// What is wrong with hand-written EffectScript, for the editor to say in words.
    public enum Problem: Sendable, Equatable { case json, name, emoji, tooLarge }

    /// The problem behind an error `normalized` threw.
    public static func problem(of error: HaloError) -> Problem {
        switch error {
        case .invalidInput("EFFECT_SCRIPT_NAME"): .name
        case .invalidInput("EFFECT_SCRIPT_EMOJI"): .emoji
        case .invalidInput("EFFECT_RECIPE"): .tooLarge
        default: .json
        }
    }

    /// A design's recipe pretty-printed, as the starting point for editing it by hand.
    public static func pretty(_ json: String) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else { return json }
        return text
    }
}
