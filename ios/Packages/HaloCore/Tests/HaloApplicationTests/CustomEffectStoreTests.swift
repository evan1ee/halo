import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Synchronization
import Testing

/// The person's own Halo Emoji library: saves survive a new store (an app restart), edits keep the id and bump the
/// revision, deletes stick, and a failed write changes nothing.
@MainActor @Suite("Custom effect store")
struct CustomEffectStoreTests {
    final class MemoryPort: CustomEffectPort {
        let stored = Mutex<CustomEffectLibrary?>(nil)
        let failWrites = Mutex(false)
        let failReads = Mutex(false)

        func load() throws(HaloError) -> CustomEffectLibrary {
            if failReads.withLock({ $0 }) { throw .storage(.corrupted) }
            return stored.withLock { $0 } ?? CustomEffectLibrary()
        }

        func save(_ library: CustomEffectLibrary) throws(HaloError) {
            if failWrites.withLock({ $0 }) { throw .storage(.unavailable) }
            stored.withLock { $0 = library }
        }
    }

    final class Box<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
    }

    let port = MemoryPort()
    let clock = Box(Date(timeIntervalSince1970: 1_000))
    let ids = Box(0)

    func script(_ name: String, emoji: String = "🚀") -> String {
        #"{"meta":{"name":"\#(name)"},"characters":[{"emoji":"\#(emoji)"}]}"#
    }

    func store() -> CustomEffectStore {
        CustomEffectStore(port: port, now: { [clock] in clock.value },
                          makeID: { [ids] in ids.value += 1; return EffectID("custom.\(ids.value)") },
                          makeCreatorID: { "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa" })
    }

    @Test func aSavedRecipeSurvivesARestart() throws {
        let first = store()
        #expect(first.phase == .ready)
        #expect(first.effects.isEmpty)
        let saved = try first.save(script: script("Lift off", emoji: "🚀"))
        #expect(saved.id == EffectID("custom.1"))
        #expect(saved.revision == 1)

        let restarted = store()
        #expect(restarted.effects == [saved])
        #expect(restarted.effect(saved.id)?.recipe.contains("cr_aaaaaaaaaaaaaaaaaaaaaaaaaa") == true)
        #expect(port.stored.withLock { $0?.creatorID } == "cr_aaaaaaaaaaaaaaaaaaaaaaaaaa")
    }

    @Test func newestComesFirst() throws {
        let store = store()
        try store.save(script: script("One"))
        try store.save(script: script("Two"))
        #expect(store.effects.map(\.name) == ["Two", "One"])
    }

    @Test func editingKeepsTheIDAndCreationDateAndBumpsTheRevision() throws {
        let store = store()
        let original = try store.save(script: script("Lift off", emoji: "🚀"))
        clock.value = Date(timeIntervalSince1970: 2_000)
        let edited = try store.save(script: script("Beam up", emoji: "🛸"), editing: original.id)
        #expect(edited.id == original.id)
        #expect(edited.revision == 2)
        #expect(edited.createdAt == original.createdAt)
        #expect(edited.updatedAt == Date(timeIntervalSince1970: 2_000))
        #expect(edited.recipe.contains("\"revision\":2"))
        #expect(store.effects.map(\.emoji) == ["🛸"])
    }

    @Test func deleteSticksAcrossARestart() throws {
        let store = store()
        let saved = try store.save(script: script("Gone"))
        try store.delete(saved.id)
        #expect(store.effects.isEmpty)
        #expect(self.store().effects.isEmpty)
    }

    @Test func aFailedWriteChangesNothing() throws {
        let store = store()
        let kept = try store.save(script: script("Kept"))
        port.failWrites.withLock { $0 = true }
        #expect(throws: HaloError.storage(.unavailable)) { try store.save(script: script("Lost")) }
        #expect(throws: HaloError.storage(.unavailable)) { try store.delete(kept.id) }
        #expect(store.effects == [kept])
    }

    @Test func anInvalidRecipeIsNotSaved() {
        let store = store()
        #expect(throws: HaloError.invalidInput("EFFECT_SCRIPT_EMOJI")) { try store.save(script: script("Bad", emoji: "x")) }
        #expect(store.effects.isEmpty)
        #expect(port.stored.withLock { $0 } == nil)
    }

    @Test func anUnreadableLibraryIsReportedNotErased() {
        port.failReads.withLock { $0 = true }
        let store = store()
        #expect(store.phase == .failed(.storage(.corrupted)))
        #expect(port.stored.withLock { $0 } == nil)
    }

    @Test func draftsUseTheEditedIDWithoutSaving() throws {
        let store = store()
        let saved = try store.save(script: script("Draft"))
        let draft = try store.draftRecipe(script: script("Draft 2"), editing: saved.id)
        #expect(draft.contains(saved.id.rawValue))
        #expect(draft.contains("\"revision\":2"))
        #expect(store.effects == [saved])
    }
}
