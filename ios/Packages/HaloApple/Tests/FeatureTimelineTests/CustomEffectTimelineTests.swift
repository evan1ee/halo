import Foundation
import HaloApplication
import HaloDomain
import HaloFX
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

/// User-made Halo Emoji against the real engine: the starter recipe plays, and a
/// sent one carries the recipe whole with a fresh seed per send.
@MainActor @Suite("Custom Halo Emoji (engine)", .serialized)
struct CustomEffectTimelineTests {
    let id = CustomEffect.newID()
    let creator = "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa"
    let engine = HaloFXEngine(library: .haloEmoji)

    @Test func theStarterRecipePlaysAndABrokenOneIsRefused() throws {
        let starter = try CustomEffectScript.normalized(CustomEffectScript.starter, id: id, revision: 1, creatorID: creator).recipe
        #expect(engine.validate(Data(starter.utf8)).problems == [])

        let broken = starter.replacingOccurrences(of: "fx.magic.sparkles", with: "fx.not.real")
        #expect(!engine.validate(Data(broken.utf8)).isPlayable)
    }

    /// Before the first save there is no creator id yet; the editor enables Save only when the engine accepts the draft.
    @Test func aFirstDraftIsAcceptedByTheEngine() throws {
        let store = CustomEffectStore(port: EmptyCustomEffects())
        let draft = try store.draftRecipe(script: CustomEffectScript.starter)
        #expect(engine.validate(Data(draft.utf8)).problems == [])
    }

    @Test func eachSendCarriesTheRecipeWithItsOwnSeed() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room, items: [])
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await model.start()
        let recipe = #"{"meta":{"name":"Lift off"},"characters":[{"emoji":"🚀"}]}"#
        let effect = CustomEffect(id: id, emoji: "🚀", name: "Lift off", recipe: recipe, revision: 1,
                                  createdAt: Date(), updatedAt: Date())
        #expect(await model.interactive.sendCustomEffect(effect))
        #expect(await model.interactive.sendCustomEffect(effect, text: "hi", intensity: .epic))

        let sent = port.sentInteractive(in: room)
        let roots = try sent.map { outgoing in
            let object = try #require(try JSONSerialization.jsonObject(with: outgoing.payload) as? [String: Any])
            return try JSONDecoder().decode(EffectModule.Root.self, from: JSONSerialization.data(withJSONObject: try #require(object["data"])))
        }
        #expect(roots.count == 2)
        #expect(roots.allSatisfy { $0.recipe == recipe && $0.effect == id && $0.variation == EffectModule.currentVariation })
        #expect(roots.first?.seed != nil && roots.first?.seed != roots.last?.seed)
        #expect(roots.last?.text == "hi")
        #expect(roots.last?.intensity == HaloDomain.EffectIntensity.epic.rawValue)
        #expect(sent.first?.body == "🚀 sent Lift off")
        await model.stop()
    }
}

private struct EmptyCustomEffects: CustomEffectPort {
    func load() throws(HaloError) -> CustomEffectLibrary { CustomEffectLibrary() }
    func save(_ library: CustomEffectLibrary) throws(HaloError) {}
}
