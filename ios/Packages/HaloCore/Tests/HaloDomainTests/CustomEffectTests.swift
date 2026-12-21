import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// User-made Halo Emoji: the form writes halo-emoji Schema 5 in its own vocabulary, hand-written EffectScript keeps its
/// content, and a custom root carries the recipe whole with a seed of its own.
@Suite("Custom Halo Emoji")
struct CustomEffectTests {
    let id = CustomEffect.newID(UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!)  // swiftlint:disable:this force_unwrapping
    let creator = "cr_abcdefghijklmnopqrstuvwxyz"

    func object(_ json: String) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    @Test func idsAreStableCustomAndInTheRecipeIDPattern() {
        #expect(id.rawValue == "custom.6f9619ff8b86d011b42d00c04fc964ff")
        #expect(CustomEffect.isCustom(id))
        #expect(!CustomEffect.isCustom(.fireworkBurst))
        #expect(id.rawValue.range(of: "^[a-z0-9][a-z0-9_.-]{0,95}$", options: .regularExpression) != nil)
    }

    @Test(arguments: [("🤩", true), ("❤️", true), ("👩‍🚀", true), ("🏄‍♂️", true), ("a", false), ("1", false), ("🤩🤩", false), ("", false)])
    func singleEmoji(_ text: String, _ valid: Bool) {
        #expect(CustomEffect.isSingleEmoji(text) == valid)
    }

    @Test func designProblemsAreListedInFormOrder() {
        var design = CustomEffectDesign(emoji: "ab", name: "  ", colors: ["red", "#00ff00"])
        #expect(design.problems == [.emoji, .name, .colors])
        design = CustomEffectDesign(name: "Hi", motion: .still, mood: nil, particles: [])
        #expect(design.problems == [.nothingToPlay])
        #expect(CustomEffectDesign(name: String(repeating: "x", count: 33)).problems == [.name])
        #expect(CustomEffectDesign(name: "Party").problems.isEmpty)
    }

    @Test func designWritesSchema5WithEveryCapabilityItUses() throws {
        let design = CustomEffectDesign(emoji: "🚀", name: " Lift off ", entrance: .bounce, motion: .spin, mood: .excited,
                                        particles: [.confetti, .glow], colors: ["#FFD54F", "#ff6b9d"], strength: 0.9,
                                        sound: .fanfare, haptic: .impact, length: .long)
        let recipe = try object(design.recipe(id: id, revision: 3, creatorID: creator))
        #expect(recipe["format"] as? String == "halo-emoji.recipe")
        #expect(recipe["schema"] as? Int == 5)
        #expect(recipe["id"] as? String == id.rawValue)
        let meta = try #require(recipe["meta"] as? [String: Any])
        #expect(meta["name"] as? String == "Lift off")
        #expect(meta["revision"] as? Int == 3)
        #expect((meta["author"] as? [String: String]) == ["kind": "creator", "id": creator])
        #expect((meta["sharing"] as? [String: String]) == ["permission": "recipient-only"])
        let requires = try #require(recipe["requires"] as? [String: Any])
        #expect(requires["capabilities"] as? [String] == [
            "emoji.character", "emoji.keyframes", "expression.happy.excited", "fx.celebration.confetti", "fx.light.glow",
            "audio.tracks", "audio.sound.fanfare", "haptic.impact", "haptic.style.medium",
        ])
        let character = try #require((recipe["characters"] as? [[String: Any]])?.first)
        #expect(character["emoji"] as? String == "🚀")
        #expect(character["duration"] as? Double == 4)
        #expect((character["enter"] as? [String: Any])?["style"] as? String == "bounce")
        let fx = try #require(recipe["fx"] as? [[String: Any]])
        #expect(fx.map { $0["fx"] as? String } == ["fx.celebration.confetti", "fx.light.glow"])
        #expect(fx.first?["colors"] as? [String] == ["#ffd54f", "#ff6b9d"])
        #expect(fx.allSatisfy { ($0["start"] as? Double ?? 9) + ($0["duration"] as? Double ?? 9) <= 4 })
    }

    @Test func aQuietStillDesignNamesNoAudioHapticsOrKeyframes() throws {
        let design = CustomEffectDesign(name: "Glow", motion: .still, particles: [.glow], sound: nil, haptic: nil)
        let recipe = try object(design.recipe(id: id, revision: 1, creatorID: creator))
        #expect(recipe["audio"] == nil)
        #expect(recipe["haptics"] == nil)
        #expect(recipe["expressions"] == nil)
        #expect((recipe["characters"] as? [[String: Any]])?.first?["keyframes"] == nil)
        #expect((recipe["requires"] as? [String: Any])?["capabilities"] as? [String] == ["emoji.character", "fx.light.glow"])
    }

    @Test func theSameDesignAlwaysWritesTheSameBytes() throws {
        let design = CustomEffectDesign(name: "Same")
        #expect(try design.recipe(id: id, revision: 1, creatorID: creator) == design.recipe(id: id, revision: 1, creatorID: creator))
    }

    @Test func anInvalidDesignWritesNoRecipe() {
        #expect(throws: HaloError.invalidInput("EFFECT_DESIGN")) { try CustomEffectDesign(name: "").recipe(id: id, revision: 1, creatorID: creator) }
    }

    @Test func everyMotionAndParticleFitsInsideTheShortestLength() throws {
        for motion in CustomEffectDesign.Motion.allCases {
            let design = CustomEffectDesign(name: "M", motion: motion, particles: CustomEffectDesign.Particle.allCases, length: .short)
            let recipe = try object(design.recipe(id: id, revision: 1, creatorID: creator))
            let keyframes = (recipe["characters"] as? [[String: Any]])?.first?["keyframes"] as? [[String: Any]] ?? []
            #expect(keyframes.allSatisfy { ($0["t"] as? Double ?? 9) < 2 }, "\(motion)")
            let fx = try #require(recipe["fx"] as? [[String: Any]])
            #expect(fx.allSatisfy { ($0["duration"] as? Double ?? 0) > 0 && ($0["start"] as? Double ?? 9) + ($0["duration"] as? Double ?? 9) <= 2 })
        }
    }

    // MARK: EffectScript

    @Test func scriptKeepsItsContentAndTakesHalosIDRevisionAndAuthor() throws {
        let script = #"{"format":"halo-emoji.recipe","schema":5,"id":"mine","meta":{"name":"Wave","author":{"kind":"creator","id":"cr_someoneelse"}},"characters":[{"id":"a","emoji":"👋","at":[0.5,0.5]}]}"#
        let normalized = try CustomEffectScript.normalized(script, id: id, revision: 2, creatorID: creator)
        #expect(normalized.emoji == "👋")
        #expect(normalized.name == "Wave")
        let recipe = try object(normalized.recipe)
        #expect(recipe["id"] as? String == id.rawValue)
        let meta = try #require(recipe["meta"] as? [String: Any])
        #expect(meta["revision"] as? Int == 2)
        #expect((meta["author"] as? [String: String])?["id"] == creator)
        #expect((recipe["characters"] as? [[String: Any]])?.first?["at"] as? [Double] == [0.5, 0.5])
    }

    @Test(arguments: [
        ("not json", "EFFECT_SCRIPT_JSON"),
        (#"{"characters":[{"emoji":"👋"}]}"#, "EFFECT_SCRIPT_NAME"),
        (#"{"meta":{"name":"x"},"characters":[{"emoji":"hi"}]}"#, "EFFECT_SCRIPT_EMOJI"),
    ])
    func scriptRefusals(_ script: String, _ reason: String) {
        #expect(throws: HaloError.invalidInput(reason)) { try CustomEffectScript.normalized(script, id: id, revision: 1, creatorID: creator) }
    }

    @Test func scriptOverTheWireLimitIsRefused() {
        let padding = String(repeating: "x", count: EffectModule.maximumRecipeBytes)
        let script = #"{"meta":{"name":"Big","summary":"\#(padding)"},"characters":[{"emoji":"👋"}]}"#
        #expect(throws: HaloError.invalidInput("EFFECT_RECIPE")) { try CustomEffectScript.normalized(script, id: id, revision: 1, creatorID: creator) }
    }

    // MARK: Wire

    @Test func aCustomRootCarriesTheRecipeAndNamesItselfInTheFallback() throws {
        let recipe = try CustomEffectDesign(emoji: "🚀", name: "Lift off").recipe(id: id, revision: 1, creatorID: creator)
        let outgoing = try EffectModule.outgoingCustomRecipe(id, recipeJSON: recipe, text: nil, seed: 42)
        #expect(outgoing.body == "🚀 sent Lift off")
        let object = try #require(try JSONSerialization.jsonObject(with: outgoing.payload) as? [String: Any])
        let root = try JSONDecoder().decode(EffectModule.Root.self, from: JSONSerialization.data(withJSONObject: try #require(object["data"])))
        #expect(root.recipe == recipe)
        #expect(root.seed == 42)
        #expect(root.variation == EffectModule.currentVariation)
        let request = try #require(EffectResolver.resolve(root, eventID: try EventID("$e")))
        #expect(request.recipe == recipe)
        #expect(request.seed == 42)
    }

    @Test func summaryReadsOnlyASingleEmojiFromUntrustedRecipes() {
        #expect(CustomEffect.summary(ofRecipe: #"{"meta":{"name":"N"},"characters":[{"emoji":"🎉"}]}"#) == ("🎉", "N"))
        #expect(CustomEffect.summary(ofRecipe: #"{"characters":[{"emoji":"<b>"}]}"#).emoji == nil)
        #expect(CustomEffect.summary(ofRecipe: "nope").name == nil)
    }

    @Test func libraryRoundTripsAndCreatorIDsMatchTheSchema() throws {
        var random = SystemRandomNumberGenerator()
        let creatorID = CustomEffectLibrary.newCreatorID(using: &random)
        #expect(creatorID.range(of: "^cr_[a-z2-7]{26}$", options: .regularExpression) != nil)
        let effect = CustomEffect(id: id, emoji: "🚀", name: "Lift off", recipe: "{}", design: CustomEffectDesign(name: "Lift off"),
                                  revision: 1, createdAt: Date(timeIntervalSince1970: 10), updatedAt: Date(timeIntervalSince1970: 20))
        let library = CustomEffectLibrary(creatorID: creatorID, effects: [effect])
        #expect(try JSONDecoder().decode(CustomEffectLibrary.self, from: JSONEncoder().encode(library)) == library)
    }
}
