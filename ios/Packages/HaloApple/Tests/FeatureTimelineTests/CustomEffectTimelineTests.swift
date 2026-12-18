import Foundation
import HaloApplication
import HaloDomain
import HaloFX
import HaloFXArchive
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

/// User-made Halo Emoji against the real engine: every choice the Designer offers writes a recipe halo-emoji plays, and a
/// sent one carries the recipe whole with a fresh seed per send.
@MainActor @Suite("Custom Halo Emoji (engine)", .serialized)
struct CustomEffectTimelineTests {
    let id = CustomEffect.newID()
    let creator = "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa"
    let engine = HaloFXEngine(library: .haloEmojiWithArchive)

    func problems(_ design: CustomEffectDesign) throws -> [String] {
        engine.validate(Data(try design.recipe(id: id, revision: 1, creatorID: creator).utf8)).problems
    }

    @Test func theDefaultDesignPlays() throws {
        #expect(try problems(CustomEffectDesign(name: "Default")) == [])
    }

    @Test func everyMotionEntranceAndLengthPlays() throws {
        for motion in CustomEffectDesign.Motion.allCases {
            for entrance in CustomEffectDesign.Entrance.allCases {
                for length in CustomEffectDesign.Length.allCases {
                    let design = CustomEffectDesign(name: "M", entrance: entrance, motion: motion, length: length)
                    #expect(try problems(design) == [], "\(motion) \(entrance) \(length)")
                }
            }
        }
    }

    @Test func everyExpressionPlays() throws {
        for mood in CustomEffectDesign.Mood.allCases {
            #expect(try problems(CustomEffectDesign(name: "E", mood: mood)) == [], "\(mood)")
        }
    }

    @Test func everyParticleAloneAndAllTogetherPlay() throws {
        for particle in CustomEffectDesign.Particle.allCases {
            #expect(try problems(CustomEffectDesign(name: "P", particles: [particle])) == [], "\(particle)")
        }
        #expect(try problems(CustomEffectDesign(name: "All", particles: CustomEffectDesign.Particle.allCases, strength: 1)) == [])
    }

    @Test func everySoundAndHapticPlays() throws {
        for sound in CustomEffectDesign.Sound.allCases {
            #expect(try problems(CustomEffectDesign(name: "S", sound: sound)) == [], "\(sound)")
        }
        for haptic in CustomEffectDesign.Haptic.allCases {
            #expect(try problems(CustomEffectDesign(name: "H", haptic: haptic)) == [], "\(haptic)")
        }
        #expect(try problems(CustomEffectDesign(name: "Quiet", sound: nil, haptic: nil)) == [])
    }

    @Test func handWrittenScriptFromADesignPlaysAndBrokenScriptIsRefused() throws {
        let designed = try CustomEffectDesign(emoji: "👋", name: "Wave").recipe(id: id, revision: 1, creatorID: creator)
        let script = try CustomEffectScript.normalized(CustomEffectScript.pretty(designed), id: id, revision: 2, creatorID: creator)
        #expect(engine.validate(Data(script.recipe.utf8)).isPlayable)

        let broken = designed.replacingOccurrences(of: "\"fx.magic.sparkles\"", with: "\"fx.not.real\"")
        #expect(!engine.validate(Data(broken.utf8)).isPlayable)
    }

    @Test func eachSendCarriesTheRecipeWithItsOwnSeed() async throws {
        let room = try RoomID("!r:x.org")
        let port = FakeTimelinePort()
        port.addRoom(room, items: [])
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room))
        await model.start()
        let recipe = try CustomEffectDesign(emoji: "🚀", name: "Lift off").recipe(id: id, revision: 1, creatorID: creator)
        let effect = CustomEffect(id: id, emoji: "🚀", name: "Lift off", recipe: recipe, design: nil, revision: 1,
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
