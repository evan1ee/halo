import Foundation
import HaloFoundation

/// A Halo Emoji's recipe: the person's own Schema 5 JSON, kept as written except for the fields Halo owns.
public enum CustomEffectScript {
    /// What a new Halo Emoji opens with: a small recipe that plays as it is, to edit from.
    // l10n:exempt: recipe JSON, not interface text
    public static let starter = """
    {
      "format": "halo-emoji.recipe",
      "schema": 5,
      "meta": { "name": "My Halo Emoji", "category": "custom", "tags": ["custom"] },
      "requires": {
        "registry": 20,
        "capabilities": ["emoji.character", "fx.magic.sparkles", "fx.light.glow", "audio.tracks", "audio.sound.sparklePing", "haptic.tap"],
        "audio": "preferred",
        "haptics": "preferred",
        "fallback": "none"
      },
      "characters": [
        { "id": "hero", "role": "lead", "emoji": "🤩", "at": [0.5, 0.55], "scale": 1.25, "start": 0, "duration": 2.8,
          "enter": { "style": "pop", "duration": 0.25 }, "exit": { "style": "fade", "duration": 0.4 } }
      ],
      "fx": [
        { "fx": "fx.magic.sparkles", "at": { "character": "hero" }, "start": 0.3, "duration": 2.2, "intensity": 0.85 },
        { "fx": "fx.light.glow", "at": { "character": "hero" }, "start": 0.42, "duration": 2, "intensity": 0.85 }
      ],
      "audio": { "tracks": [{ "role": "impact", "events": [{ "t": 0.3, "sound": "sparklePing", "gain": 0.9 }] }] },
      "haptics": { "tracks": [{ "events": [{ "t": 0.3, "kind": "tap", "intensity": 0.7 }] }] }
    }
    """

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

    /// What is wrong with a recipe, for the editor to say in words.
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

    /// A stored recipe pretty-printed, for editing.
    public static func pretty(_ json: String) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else { return json }
        return text
    }
}
