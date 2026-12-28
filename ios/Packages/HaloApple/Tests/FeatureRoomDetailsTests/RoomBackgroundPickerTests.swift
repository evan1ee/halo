@testable import FeatureRoomDetails
import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Testing

@MainActor @Suite("Room background picker")
struct RoomBackgroundPickerTests {
    private struct Port: RoomBackgroundPort {
        var index: [String: RoomBackground]
        var colors: [String: String] = [:]
        func load() throws(HaloError) -> [String: RoomBackground] { index }
        func save(_ backgrounds: [String: RoomBackground]) throws(HaloError) {}
        func loadMessageColors() throws(HaloError) -> [String: String] { colors }
        func saveMessageColors(_ colors: [String: String]) throws(HaloError) {}
        func addPhoto(_ data: Data) async throws(HaloError) -> String { "photo" }
        func removePhoto(_ name: String) {}
        func photoURL(_ name: String) -> URL { URL(fileURLWithPath: "/backgrounds/\(name)") }
    }

    @Test("a room's own message colours are used; a pair this build doesn't have follows Settings")
    func mapsMessageColors() throws {
        let rooms = try ["!own:x.org", "!newer:x.org", "!none:x.org"].map { try RoomID($0) }
        let store = RoomBackgroundStore()
        store.attach(Port(index: [:], colors: [rooms[0].rawValue: "ocean", rooms[1].rawValue: "from-a-newer-build"]))
        #expect(store.bubbleTheme(for: rooms[0]) == .ocean)
        #expect(store.bubbleTheme(for: rooms[1]) == nil)
        #expect(store.bubbleTheme(for: rooms[2]) == nil)
    }

    @Test("a stored choice is drawn; a scene this build doesn't know is the plain background")
    func mapsChoices() throws {
        let rooms = try ["!scene:x.org", "!photo:x.org", "!newer:x.org", "!none:x.org", "!plain:x.org"].map { try RoomID($0) }
        let tuned = PhotoBackgroundAdjustments(blur: 10, dim: 0.28, autoDimInDarkMode: false)
        let graphicStyle = GraphicBackgroundStyle(palette: "azure", intensity: .vivid, darkStyle: .tintedCanvas)
        let store = RoomBackgroundStore()
        store.attach(Port(index: [
            RoomBackground.defaultKey: .scene("meadow", showsPattern: false),
            rooms[0].rawValue: .scene("lagoon", showsPattern: false),
            rooms[1].rawValue: .photo("p1", adjustments: tuned),
            rooms[2].rawValue: .scene("from-a-newer-build"),
            rooms[4].rawValue: .plain,
        ]))
        #expect(store.defaultBackdrop == .scene(.meadow, showsPattern: false))
        #expect(store.backdrop(for: rooms[0]) == .scene(.lagoon, showsPattern: false))
        #expect(store.backdrop(for: rooms[1]) == .photo(URL(fileURLWithPath: "/backgrounds/p1"), style: .init(blur: 10, dim: 0.28, autoDimInDarkMode: false)))
        #expect(store.backdrop(for: rooms[2]) == nil)
        #expect(store.backdrop(for: rooms[3]) == .scene(.meadow, showsPattern: false))
        #expect(store.backdrop(for: rooms[4]) == nil)
        #expect(RoomBackgroundPicker.name(of: .scene("from-a-newer-build")) == RoomBackgroundPicker.name(of: nil))

        let graphicRoom = try RoomID("!graphic:x.org")
        let unknownGraphic = try RoomID("!unknown-graphic:x.org")
        let gStore = RoomBackgroundStore()
        gStore.attach(Port(index: [
            graphicRoom.rawValue: .graphic("cosmos", style: graphicStyle),
            unknownGraphic.rawValue: .graphic("from-a-newer-build"),
        ]))
        #expect(gStore.backdrop(for: graphicRoom)
            == .graphic(.cosmos, style: .init(palette: .azure, intensity: .vivid, darkStyle: .tintedCanvas)))
        #expect(gStore.backdrop(for: unknownGraphic) == nil)
        #expect(RoomBackgroundPicker.name(of: .graphic("from-a-newer-build")) == RoomBackgroundPicker.name(of: nil))
    }
}
