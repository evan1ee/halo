import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// User-made Halo Emoji: a recipe keeps its own content, and a custom root carries the recipe whole with a seed of its own.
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

    @Test func theStarterRecipeSavesAsItIs() throws {
        let normalized = try CustomEffectScript.normalized(CustomEffectScript.starter, id: id, revision: 1, creatorID: creator)
        #expect(normalized.emoji == "🤩")
        #expect(normalized.name == "My Halo Emoji")
    }

    // MARK: Recipes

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
        let recipe = #"{"meta":{"name":"Lift off"},"characters":[{"emoji":"🚀"}]}"#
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
        let effect = CustomEffect(id: id, emoji: "🚀", name: "Lift off", recipe: "{}",
                                  revision: 1, createdAt: Date(timeIntervalSince1970: 10), updatedAt: Date(timeIntervalSince1970: 20))
        let library = CustomEffectLibrary(creatorID: creatorID, effects: [effect])
        #expect(try JSONDecoder().decode(CustomEffectLibrary.self, from: JSONEncoder().encode(library)) == library)
    }

    /// Libraries written while there was a Designer carry a `design` object; their recipes must still load.
    @Test func aLibraryWithASavedDesignStillLoads() throws {
        let json = #"{"format":1,"effects":[{"id":"custom.1","emoji":"🚀","name":"Old","recipe":"{}","design":{"emoji":"🚀"},"revision":1,"createdAt":10,"updatedAt":20}]}"#
        let library = try JSONDecoder().decode(CustomEffectLibrary.self, from: Data(json.utf8))
        #expect(library.effects.map(\.name) == ["Old"])
    }
}
