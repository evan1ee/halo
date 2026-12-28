import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Synchronization
import Testing

/// A room's background is the person's own choice: it survives a restart, inherits the global default when not overridden,
/// keeps photos when tuning adjustments, and deletes photos no entry references any more.
@MainActor @Suite("Room background store")
struct RoomBackgroundStoreTests {
    final class MemoryPort: RoomBackgroundPort {
        struct State {
            var index: [String: RoomBackground] = [:]
            var photos: Set<String> = []
            var added = 0
            var colors: [String: String] = [:]
            var failReads = false
            var failWrites = false
        }
        let state = Mutex(State())
        /// Runs while a picture is being prepared.
        let whileAdding = Mutex<(@MainActor @Sendable () throws -> Void)?>(nil)

        func load() throws(HaloError) -> [String: RoomBackground] {
            let (index, fails) = state.withLock { ($0.index, $0.failReads) }
            if fails { throw .storage(.unavailable) }
            return index
        }
        func save(_ backgrounds: [String: RoomBackground]) throws(HaloError) {
            if state.withLock({ $0.failWrites }) { throw .storage(.unavailable) }
            state.withLock { $0.index = backgrounds }
        }
        func loadMessageColors() throws(HaloError) -> [String: String] { state.withLock { $0.colors } }
        func saveMessageColors(_ colors: [String: String]) throws(HaloError) {
            if state.withLock({ $0.failWrites }) { throw .storage(.unavailable) }
            state.withLock { $0.colors = colors }
        }
        func addPhoto(_ data: Data) async throws(HaloError) -> String {
            let name = state.withLock { state in
                state.added += 1
                let name = "photo-\(state.added)"
                state.photos.insert(name)
                return name
            }
            let hook = whileAdding.withLock { hook in defer { hook = nil }; return hook }
            do { try await hook?() } catch { throw .internal(code: "TEST") }
            return name
        }
        func removePhoto(_ name: String) { state.withLock { _ = $0.photos.remove(name) } }
        func photoURL(_ name: String) -> URL { URL(fileURLWithPath: "/backgrounds/\(name)") }
        var photos: Set<String> { state.withLock { $0.photos } }
    }

    let port = MemoryPort()
    let room: RoomID
    let other: RoomID

    init() throws {
        room = try RoomID("!a:example.org")
        other = try RoomID("!b:example.org")
    }

    private func store() -> RoomBackgroundStore {
        let store = RoomBackgroundStore()
        store.attach(port)
        return store
    }

    @Test func eachRoomKeepsItsOwnChoiceAcrossARestart() async throws {
        let first = store()
        try first.setScene("dawn", for: room)
        try await first.setPhoto(Data([1]), for: other)
        let restarted = store()
        #expect(restarted.background(for: room) == .scene("dawn"))
        #expect(restarted.background(for: other) == .photo("photo-1"))
    }

    @Test func aRoomsMessageColorsAreItsOwnAndSurviveARestart() throws {
        let first = store()
        try first.setMessageColors("ocean", for: room)
        #expect(first.messageColors(for: other) == nil)
        let restarted = store()
        #expect(restarted.messageColors(for: room) == "ocean")
        try restarted.setMessageColors(nil, for: room)
        #expect(store().messageColors(for: room) == nil)
    }

    @Test func messageColorsThatCouldNotBeSavedAreNotShown() throws {
        let store = store()
        port.state.withLock { $0.failWrites = true }
        #expect(throws: HaloError.self) { try store.setMessageColors("mint", for: room) }
        #expect(store.messageColors(for: room) == nil)
        store.detach()
        #expect(throws: HaloError.self) { try store.setMessageColors("mint", for: room) }
    }

    @Test func aReplacedOrClearedPhotoIsDeleted() async throws {
        let store = store()
        try await store.setPhoto(Data([1]), for: room)
        try await store.setPhoto(Data([2]), for: room)
        #expect(port.photos == ["photo-2"])
        try store.setScene("sand", for: room)
        #expect(port.photos.isEmpty)
        try store.clear(room)
        #expect(store.background(for: room) == nil)
        #expect(port.state.withLock { $0.index.isEmpty })
    }

    @Test func aFailedWriteKeepsThePreviousChoiceAndLeavesNoPhoto() async throws {
        let store = store()
        try await store.setPhoto(Data([1]), for: room)
        port.state.withLock { $0.failWrites = true }
        #expect(throws: HaloError.storage(.unavailable)) { try store.setScene("dawn", for: room) }
        await #expect(throws: HaloError.storage(.unavailable)) { try await store.setPhoto(Data([2]), for: room) }
        #expect(store.background(for: room) == .photo("photo-1"))
        #expect(port.photos == ["photo-1"])
    }

    @Test("an index that can't be read yet is never overwritten: the other rooms' choices would be lost")
    func anUnreadIndexIsKept() throws {
        port.state.withLock { $0.index = [other.rawValue: .scene("sand")]; $0.failReads = true }
        let store = store()
        #expect(throws: HaloError.storage(.unavailable)) { try store.setScene("dawn", for: room) }
        port.state.withLock { $0.failReads = false }
        try store.setScene("dawn", for: room)
        #expect(port.state.withLock { $0.index } == [other.rawValue: .scene("sand"), room.rawValue: .scene("dawn")])
    }

    @Test func aChoiceMadeWhileAPhotoIsPreparedWins() async throws {
        let store = store()
        let room = room
        port.whileAdding.withLock { $0 = { try store.setScene("dawn", for: room) } }
        try await store.setPhoto(Data([1]), for: room)
        #expect(store.background(for: room) == .scene("dawn"))
        #expect(port.photos.isEmpty)
    }

    @Test func aPhotoThatFinishesAfterSignOutIsDropped() async throws {
        let store = store()
        port.whileAdding.withLock { $0 = { store.detach() } }
        try await store.setPhoto(Data([1]), for: room)
        #expect(port.photos.isEmpty)
        #expect(port.state.withLock { $0.index.isEmpty })
        #expect(throws: HaloError.storage(.unavailable)) { try store.setScene("dawn", for: room) }
    }

    @Test("global default applies to rooms without an override and can be overridden with plain")
    func globalDefaultAndPlainOverride() throws {
        let store = store()
        try store.setDefaultScene("meadow")
        #expect(store.defaultBackground == .scene("meadow"))
        #expect(store.override(for: room) == nil)
        #expect(store.background(for: room) == .scene("meadow"))
        #expect(store.background(for: other) == .scene("meadow"))

        try store.setPlain(for: room)
        #expect(store.override(for: room) == .plain)
        #expect(store.background(for: room) == nil)
        #expect(store.background(for: other) == .scene("meadow"))

        try store.clear(room)
        #expect(store.override(for: room) == nil)
        #expect(store.background(for: room) == .scene("meadow"))

        try store.clearDefault()
        #expect(store.defaultBackground == nil)
        #expect(store.background(for: room) == nil)

        try store.setPlain(for: room)
        #expect(port.state.withLock { $0.index.isEmpty })
    }

    @Test("updating photo adjustments keeps the underlying photo file intact")
    func photoAdjustmentsKeepFile() async throws {
        let store = store()
        let tuned = PhotoBackgroundAdjustments(blur: 8, dim: 0.3, autoDimInDarkMode: false)

        try await store.setPhoto(Data([1]), for: room)
        try store.updatePhotoAdjustments(tuned, for: room)
        #expect(port.photos == ["photo-1"])
        #expect(store.background(for: room) == .photo("photo-1", adjustments: tuned))

        try await store.setDefaultPhoto(Data([2]))
        try store.updateDefaultPhotoAdjustments(tuned)
        #expect(port.photos == ["photo-1", "photo-2"])
        #expect(store.defaultBackground == .photo("photo-2", adjustments: tuned))

        try store.clear(room)
        #expect(port.photos == ["photo-2"])
        #expect(store.background(for: room) == .photo("photo-2", adjustments: tuned))

        try store.clearDefault()
        #expect(port.photos.isEmpty)
    }

    @Test("toggling pattern works for both room scenes and the global default")
    func patternToggle() throws {
        let store = store()
        try store.setDefaultScene("lagoon")
        try store.setDefaultShowsPattern(false)
        #expect(store.defaultBackground == .scene("lagoon", showsPattern: false))
        #expect(store.background(for: room) == .scene("lagoon", showsPattern: false))

        try store.setShowsPattern(true, for: room)
        #expect(store.background(for: room) == .scene("lagoon", showsPattern: true))
        #expect(store.defaultBackground == .scene("lagoon", showsPattern: false))
    }

    @Test("legacy JSON entries decode with default pattern and photo adjustments, and out-of-range values clamp")
    func legacyCodableAndClamping() throws {
        let decoder = JSONDecoder()
        let legacyScene = try decoder.decode(RoomBackground.self, from: Data(#"{"scene":"dawn"}"#.utf8))
        #expect(legacyScene == .scene("dawn", showsPattern: true))

        let legacyPhoto = try decoder.decode(RoomBackground.self, from: Data(#"{"photo":"p1"}"#.utf8))
        #expect(legacyPhoto == .photo("p1", adjustments: .default))

        let clamped = PhotoBackgroundAdjustments(blur: 99, dim: -1, autoDimInDarkMode: false)
        #expect(clamped.blur == 24)
        #expect(clamped.dim == 0)
        #expect(clamped.autoDimInDarkMode == false)

        let plain = try decoder.decode(RoomBackground.self, from: JSONEncoder().encode(RoomBackground.plain))
        #expect(plain == .plain)
    }

    @Test("graphic backgrounds save per-room and globally, support style updates, and decode unknown style values safely")
    func graphicBackgrounds() throws {
        let store = store()
        let custom = GraphicBackgroundStyle(palette: "azure", intensity: .vivid, darkStyle: .tintedCanvas)

        try store.setDefaultGraphic("everyday")
        #expect(store.defaultBackground == .graphic("everyday", style: .default))
        #expect(store.background(for: room) == .graphic("everyday", style: .default))

        try store.updateDefaultGraphicStyle(custom)
        #expect(store.defaultBackground == .graphic("everyday", style: custom))

        try store.setGraphic("cosmos", for: room)
        #expect(store.background(for: room) == .graphic("cosmos", style: .default))
        try store.updateGraphicStyle(custom, for: room)
        #expect(store.background(for: room) == .graphic("cosmos", style: custom))

        let decoder = JSONDecoder()
        let futureStyle = try decoder.decode(
            RoomBackground.self,
            from: Data(#"{"graphic":"cosmos","style":{"palette":"iris","intensity":"ultra","darkStyle":"future"}}"#.utf8)
        )
        #expect(futureStyle == .graphic("cosmos", style: GraphicBackgroundStyle(palette: "iris", intensity: .balanced, darkStyle: .oledInk)))

        let encoded = try JSONEncoder().encode(RoomBackground.graphic("peaks"))
        #expect(try decoder.decode(RoomBackground.self, from: encoded) == .graphic("peaks", style: .default))
    }
}
