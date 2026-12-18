import Foundation
import HaloFoundation

/// `express.effect`: an immutable message that plays a celebration effect. Which
/// effects exist, and what each needs to play the same everywhere, is `EffectCatalog` and `EffectResolver`.
public enum EffectModule {
    public static let kind = InteractiveKind.effect
    public static let version = 1
    public static let maximumTextLength = 200
    /// ADR-0013 W1 wire limit for custom shared recipes (32 KB canonical JSON).
    public static let maximumRecipeBytes = 32 * 1024
    /// The variation derivation new sends name (halo-emoji ADR-0031: `HaloEmojiMessageEffect.currentVariation`). Version 2
    /// gives each send its own take on the effect (heading, spin, tempo, density, the character's rock and size) from its
    /// seed; the effect itself never changes. Raise it only together with the engine.
    public static let currentVariation = 2

    public struct Root: Codable, Sendable, Equatable {
        public let effect: EffectID
        public let text: String?
        /// Chosen by the sender when the message is made, so every client draws, sounds and buzzes the same show.
        /// Roots from before it have none: clients then derive one from the event ID, which every client also shares.
        public let seed: UInt32?
        /// 1 subtle, 2 normal, 3 epic; absent means normal. Read through `EffectIntensity(wire:)`, which clamps.
        public let intensity: Int?
        /// Optional custom shared Halo Emoji Schema 5 recipe JSON (ADR-0013, <= 32 KB). Omitted for built-in catalogue effects.
        public let recipe: String?
        /// The variation derivation the show is built with (halo-emoji ADR-0031), so a message replays the same take on every
        /// device and in every later version. Roots from before it have none: they play as version 1, as they always did.
        /// Older clients ignore the key, so the envelope stays at version 1.
        public let variation: Int?

        public init(effect: EffectID, text: String? = nil, seed: UInt32? = nil, intensity: Int? = nil, recipe: String? = nil,
                    variation: Int? = nil) {
            self.effect = effect
            self.text = text
            self.seed = seed
            self.intensity = intensity
            self.recipe = recipe
            self.variation = variation
        }

        private enum CodingKeys: String, CodingKey { case effect, text, seed, intensity, recipe, variation }

        /// A `seed`, `intensity` or `variation` of the wrong type or out of range reads as absent instead of dropping the
        /// whole message, exactly as halo-emoji's `HaloEmojiMessageEffect` and Halo Web read it, so every client still
        /// plays the same show (the seed then comes from the event ID).
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            effect = try container.decode(EffectID.self, forKey: .effect)
            text = try container.decodeIfPresent(String.self, forKey: .text)
            seed = try? container.decodeIfPresent(UInt32.self, forKey: .seed)
            intensity = try? container.decodeIfPresent(Int.self, forKey: .intensity)
            recipe = try container.decodeIfPresent(String.self, forKey: .recipe)
            variation = (try? container.decodeIfPresent(Int.self, forKey: .variation)).flatMap { (1...1_000_000).contains($0) ? $0 : nil }
        }
    }

    /// The show's seed: the root's own, else FNV-1a of the event ID (the same on every launch and device).
    public static func seed(of root: Root, eventID: EventID) -> UInt64 {
        if let seed = root.seed { return UInt64(seed) }
        return eventID.rawValue.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }
    }

    /// The show's variation version: the root's own, else 1 (every root from before it).
    public static func variation(of root: Root) -> Int { root.variation ?? 1 }

    /// The effect in a root, or nil when it is unknown or too long (a newer effect name renders as its fallback text).
    public static func decode(_ envelope: InteractiveEnvelope) -> Root? {
        guard envelope.kind == kind, envelope.version == version,
              let root = InteractiveCodec.data(Root.self, from: envelope),
              (root.text?.count ?? 0) <= maximumTextLength
        else { return nil }
        if let recipe = root.recipe {
            guard !recipe.isEmpty, recipe.utf8.count <= maximumRecipeBytes else { return nil }
            return root
        }
        guard EffectCatalog.descriptor(root.effect) != nil else { return nil }
        return root
    }

    /// What other clients show (English).
    public static func fallback(_ root: Root) -> String {
        let text = root.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let descriptor = EffectCatalog.descriptor(root.effect)
        // A custom recipe names itself: its own emoji and name, read (never trusted) from the recipe.
        let custom = root.recipe.map(CustomEffect.summary(ofRecipe:))
        let sentence = descriptor?.defaultSentence ?? custom?.name.map { "sent \($0)" } ?? "sent an effect"  // l10n:exempt: message body sent to other clients
        return "\(descriptor?.emoji ?? custom?.emoji ?? "✨") \(text.isEmpty ? sentence : text)"
    }

    /// A normal intensity is left out of the payload for wire compatibility with older clients.
    public static func outgoing(_ effect: EffectID, text: String?, intensity: EffectIntensity = .normal,
                                seed: UInt32 = .random(in: .min ... .max)) throws(HaloError) -> OutgoingInteractive {
        guard EffectCatalog.descriptor(effect) != nil else { throw .invalidInput("EFFECT") }
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = Root(effect: effect, text: trimmed?.isEmpty == false ? trimmed : nil, seed: seed,
                        intensity: intensity == .normal ? nil : intensity.rawValue, variation: currentVariation)
        guard (root.text?.count ?? 0) <= maximumTextLength else { throw .invalidInput("EFFECT_TEXT") }
        return OutgoingInteractive(role: .root, body: fallback(root), payload: try InteractiveCodec.encode(kind: kind, version: version, data: root))
    }

    /// Sends a custom shared Halo Emoji Schema 5 recipe (ADR-0013 W1: <= 32 KB UTF-8 JSON) with deterministic seed.
    public static func outgoingCustomRecipe(_ effect: EffectID, recipeJSON: String, text: String?,
                                            intensity: EffectIntensity = .normal,
                                            seed: UInt32 = .random(in: .min ... .max)) throws(HaloError) -> OutgoingInteractive {
        guard !recipeJSON.isEmpty, recipeJSON.utf8.count <= maximumRecipeBytes else {
            throw .invalidInput("EFFECT_RECIPE")
        }
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        let root = Root(effect: effect, text: trimmed?.isEmpty == false ? trimmed : nil, seed: seed,
                        intensity: intensity == .normal ? nil : intensity.rawValue, recipe: recipeJSON,
                        variation: currentVariation)
        guard (root.text?.count ?? 0) <= maximumTextLength else { throw .invalidInput("EFFECT_TEXT") }
        return OutgoingInteractive(role: .root, body: fallback(root), payload: try InteractiveCodec.encode(kind: kind, version: version, data: root))
    }
}
