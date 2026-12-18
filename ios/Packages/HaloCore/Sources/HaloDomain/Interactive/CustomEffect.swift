import Foundation
import HaloFoundation

/// A Halo Emoji the person made: a Schema 5 recipe (halo-emoji ADR-0013) kept on this device and sent whole in an
/// `express.effect` root, so recipients play it without having it. Built-in catalogue effects are never stored or changed
/// here: a custom effect has its own `custom.` id, which the catalogue never uses.
///
/// Sync-ready: the id is stable across edits and devices, `revision` and `updatedAt` order concurrent edits, and the
/// library file carries a format number (`CustomEffectLibrary.format`).
public struct CustomEffect: Codable, Sendable, Equatable, Identifiable {
    /// `custom.<32 hex>`: also the recipe's `id` and the root's `effect`.
    public let id: EffectID
    public var emoji: String
    public var name: String
    /// What plays: Schema 5 recipe JSON, the source of truth.
    public var recipe: String
    /// The form the recipe was built from; nil when it was written as EffectScript by hand.
    public var design: CustomEffectDesign?
    /// Bumps on every saved edit (the recipe's `meta.revision`).
    public var revision: Int
    public let createdAt: Date
    public var updatedAt: Date

    public init(id: EffectID, emoji: String, name: String, recipe: String, design: CustomEffectDesign?, revision: Int,
                createdAt: Date, updatedAt: Date) {
        self.id = id
        self.emoji = emoji
        self.name = name
        self.recipe = recipe
        self.design = design
        self.revision = revision
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public static let idPrefix = "custom."

    /// `custom.` and 32 lowercase hex characters from `uuid`, inside the recipe id pattern `^[a-z0-9][a-z0-9_.-]{0,95}$`.
    public static func newID(_ uuid: UUID = UUID()) -> EffectID {
        EffectID(idPrefix + uuid.uuidString.lowercased().replacingOccurrences(of: "-", with: ""))
    }

    public static func isCustom(_ effect: EffectID) -> Bool { effect.rawValue.hasPrefix(idPrefix) }

    public static let maximumNameLength = 32

    /// A single emoji grapheme (ZWJ sequences and variation selectors included), as a recipe character's `emoji` must be.
    public static func isSingleEmoji(_ text: String) -> Bool {
        guard text.count == 1, let character = text.first, text.utf8.count <= 32 else { return false }
        return character.unicodeScalars.contains { $0.properties.isEmojiPresentation }
            || (character.unicodeScalars.first?.properties.isEmoji == true && character.unicodeScalars.count > 1)
    }

    /// The first character's emoji and `meta.name` of a recipe, for cards and fallback text. Nil parts when absent: an
    /// incoming recipe is untrusted, so this only reads, and the engine still validates before anything plays.
    public static func summary(ofRecipe json: String) -> (emoji: String?, name: String?) {
        guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] else { return (nil, nil) }
        let emoji = ((object["characters"] as? [[String: Any]])?.first?["emoji"] as? String).flatMap { isSingleEmoji($0) ? $0 : nil }
        let name = ((object["meta"] as? [String: Any])?["name"] as? String).map { String($0.prefix(maximumNameLength)) }
        return (emoji, name)
    }
}

/// Every custom effect on this device, and the pseudonymous creator id their recipes carry as `meta.author`
/// (halo-emoji ADR-0021: random, never derived from the account).
public struct CustomEffectLibrary: Codable, Sendable, Equatable {
    public static let currentFormat = 1
    public var format: Int
    public var creatorID: String?
    /// Newest first.
    public var effects: [CustomEffect]

    public init(format: Int = Self.currentFormat, creatorID: String? = nil, effects: [CustomEffect] = []) {
        self.format = format
        self.creatorID = creatorID
        self.effects = effects
    }

    /// `cr_` and 26 lowercase base32 characters (halo-emoji S16).
    public static func newCreatorID(using random: inout some RandomNumberGenerator) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz234567")
        return "cr_" + String((0..<26).map { _ in alphabet[Int.random(in: 0..<alphabet.count, using: &random)] })
    }
}

/// Keeps the custom effect library. Saves whole, so a reader never sees half a write.
public protocol CustomEffectPort: Sendable {
    func load() throws(HaloError) -> CustomEffectLibrary
    func save(_ library: CustomEffectLibrary) throws(HaloError)
}
