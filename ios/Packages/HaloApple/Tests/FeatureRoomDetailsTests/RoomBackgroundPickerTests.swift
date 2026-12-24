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
        func load() throws(HaloError) -> [String: RoomBackground] { index }
        func save(_ backgrounds: [String: RoomBackground]) throws(HaloError) {}
        func addPhoto(_ data: Data) async throws(HaloError) -> String { "photo" }
        func removePhoto(_ name: String) {}
        func photoURL(_ name: String) -> URL { URL(fileURLWithPath: "/backgrounds/\(name)") }
    }

    @Test("a stored choice is drawn; a scene this build doesn't know is the plain background")
    func mapsChoices() throws {
        let rooms = try ["!scene:x.org", "!photo:x.org", "!newer:x.org", "!none:x.org"].map { try RoomID($0) }
        let store = RoomBackgroundStore()
        store.attach(Port(index: [
            rooms[0].rawValue: .scene("lagoon"), rooms[1].rawValue: .photo("p1"), rooms[2].rawValue: .scene("from-a-newer-build"),
        ]))
        #expect(store.backdrop(for: rooms[0]) == .scene(.lagoon))
        #expect(store.backdrop(for: rooms[1]) == .photo(URL(fileURLWithPath: "/backgrounds/p1")))
        #expect(store.backdrop(for: rooms[2]) == nil)
        #expect(store.backdrop(for: rooms[3]) == nil)
        #expect(RoomBackgroundPicker.name(of: .scene("from-a-newer-build")) == RoomBackgroundPicker.name(of: nil))
    }
}
