import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Observable store over `CustomEffectPort`: the person's own Halo Emoji, for the Express panel and the creation sheet.
/// One instance per device, shared by every chat, so a save shows in every open panel at once.
///
/// Only checks what the domain can (form rules, JSON shape, the 32 KB wire limit); the caller asks the engine whether the
/// recipe plays (`HaloFXEngine.validate`) before calling `save`, because HaloCore does not link the engine.
@MainActor @Observable
public final class CustomEffectStore {
    public enum Phase: Sendable, Equatable { case loading, ready, failed(HaloError) }

    private let port: any CustomEffectPort
    private let now: () -> Date
    private let makeID: () -> EffectID
    private let makeCreatorID: () -> String
    private var library = CustomEffectLibrary()
    public private(set) var phase = Phase.loading

    public init(port: any CustomEffectPort, now: @escaping () -> Date = Date.init, makeID: @escaping () -> EffectID = { CustomEffect.newID() },
                makeCreatorID: @escaping () -> String = {
                    var random = SystemRandomNumberGenerator()
                    return CustomEffectLibrary.newCreatorID(using: &random)
                }) {
        self.port = port
        self.now = now
        self.makeID = makeID
        self.makeCreatorID = makeCreatorID
        load()
    }

    /// Newest first.
    public var effects: [CustomEffect] { library.effects }

    public func effect(_ id: EffectID) -> CustomEffect? { library.effects.first { $0.id == id } }

    /// Reads the library again (after a failed read, or from another process).
    public func load() {
        do {
            library = try port.load()
            phase = .ready
        } catch {
            phase = .failed(error)
        }
    }

    /// Saves a design as a new effect, or as the next revision of `editing`.
    @discardableResult
    public func save(_ design: CustomEffectDesign, editing: EffectID? = nil) throws(HaloError) -> CustomEffect {
        let (id, revision) = next(editing)
        let recipe = try design.recipe(id: id, revision: revision, creatorID: creatorID())
        return try store(CustomEffect(id: id, emoji: design.emoji, name: design.name.trimmingCharacters(in: .whitespacesAndNewlines),
                                      recipe: recipe, design: design, revision: revision, createdAt: now(), updatedAt: now()))
    }

    /// Saves hand-written EffectScript (Schema 5 JSON) as a new effect, or as the next revision of `editing`.
    @discardableResult
    public func save(script: String, editing: EffectID? = nil) throws(HaloError) -> CustomEffect {
        let (id, revision) = next(editing)
        let normalized = try CustomEffectScript.normalized(script, id: id, revision: revision, creatorID: creatorID())
        return try store(CustomEffect(id: id, emoji: normalized.emoji, name: normalized.name, recipe: normalized.recipe, design: nil,
                                      revision: revision, createdAt: now(), updatedAt: now()))
    }

    /// The recipe a design would save as, for previewing it before it is saved.
    public func draftRecipe(_ design: CustomEffectDesign, editing: EffectID? = nil) throws(HaloError) -> String {
        let (id, revision) = next(editing)
        return try design.recipe(id: id, revision: revision, creatorID: library.creatorID ?? "cr_draft")
    }

    /// The recipe hand-written EffectScript would save as, for previewing and validating it before it is saved.
    public func draftRecipe(script: String, editing: EffectID? = nil) throws(HaloError) -> String {
        let (id, revision) = next(editing)
        return try CustomEffectScript.normalized(script, id: id, revision: revision, creatorID: library.creatorID ?? "cr_draft").recipe
    }

    public func delete(_ id: EffectID) throws(HaloError) {
        var next = library
        next.effects.removeAll { $0.id == id }
        try port.save(next)
        library = next
    }

    // MARK: Internals

    private func next(_ editing: EffectID?) -> (EffectID, Int) {
        if let editing, let existing = effect(editing) { return (existing.id, existing.revision + 1) }
        return (makeID(), 1)
    }

    /// The device's creator id, made the first time it is needed and kept with the library.
    private func creatorID() -> String {
        if let id = library.creatorID { return id }
        let id = makeCreatorID()
        library.creatorID = id
        return id
    }

    private func store(_ effect: CustomEffect) throws(HaloError) -> CustomEffect {
        guard effect.recipe.utf8.count <= EffectModule.maximumRecipeBytes else { throw .invalidInput("EFFECT_RECIPE") }
        var next = library
        var saved = effect
        if let index = next.effects.firstIndex(where: { $0.id == effect.id }) {
            saved = CustomEffect(id: effect.id, emoji: effect.emoji, name: effect.name, recipe: effect.recipe, design: effect.design,
                                 revision: effect.revision, createdAt: next.effects[index].createdAt, updatedAt: effect.updatedAt)
            next.effects[index] = saved
        } else {
            next.effects.insert(saved, at: 0)
        }
        try port.save(next)
        library = next
        return saved
    }
}
