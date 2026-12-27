import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloMatrixAdapter

@Suite("A room's addresses on the server")
struct ServerRoomStateAddressesTests {
    private static let ok = (200, "{}"), none = (404, #"{"errcode":"M_NOT_FOUND"}"#)
    private static let directory = "directory/room/%23team%3Ahs.example", event = "rooms/%21r%3Ahs.example/state/m.room.canonical_alias/"
    private let team: RoomAlias

    init() throws { team = try RoomAlias("#team:hs.example") }

    @Test("announced addresses and those of the server's directory make one list; a server without the directory call has the first")
    func list() async throws {
        let state = (200, ##"{"alias":"#main:hs.example","alt_aliases":["#alt:other.org","broken"]}"##)
        let full = try await ScriptedServer([state, (200, ##"{"aliases":["#main:hs.example","#team:hs.example"]}"##)]).roomState.addresses()
        #expect(full.entries.map(\.alias.rawValue) == ["#main:hs.example", "#alt:other.org", "#team:hs.example"])
        #expect(full.entries.map(\.isAnnounced) == [true, true, false])
        let old = try await ScriptedServer([state, (404, #"{"errcode":"M_UNRECOGNIZED"}"#)]).roomState.addresses()
        #expect(old.entries.count == 2)
        await #expect(throws: HaloError.network(retryable: true)) { try await ScriptedServer([state, (502, "")]).roomState.addresses() }
    }

    @Test("the first address becomes the main one, a further one is announced beside it")
    func add() async throws {
        let first = ScriptedServer([Self.ok, Self.none, Self.ok])
        try await first.roomState.addAddress(team)
        #expect(first.calls == ["PUT \(Self.directory)", "GET \(Self.event)", "PUT \(Self.event)"])
        #expect(first.bodies[0]["room_id"] as? String == "!r:hs.example")
        #expect(first.bodies[1]["alias"] as? String == "#team:hs.example")

        let second = ScriptedServer([Self.ok, (200, ##"{"alias":"#main:hs.example","org.example":1}"##), Self.ok])
        try await second.roomState.addAddress(team)
        #expect(second.bodies[1]["alias"] as? String == "#main:hs.example" && second.bodies[1]["alt_aliases"] as? [String] == ["#team:hs.example"])
        #expect(second.bodies[1]["org.example"] as? Int == 1)
    }

    @Test("a taken address is refused; one that already leads here is announced")
    func taken() async throws {
        let taken = ScriptedServer([(409, "{}"), (200, #"{"room_id":"!other:hs.example"}"#)])
        await #expect(throws: HaloError.invalidInput("ADDRESS_TAKEN")) { try await taken.roomState.addAddress(team) }
        #expect(taken.calls.count == 2)
        let ours = ScriptedServer([(409, "{}"), (200, #"{"room_id":"!r:hs.example"}"#), Self.none, Self.ok])
        try await ours.roomState.addAddress(team)
        #expect(ours.calls.last == "PUT \(Self.event)")
    }

    @Test("a refused address says why", arguments: [
        ((400, #"{"errcode":"M_INVALID_PARAM"}"#), HaloError.invalidInput("ADDRESS_INVALID")),
        ((400, #"{"errcode":"M_EXCLUSIVE"}"#), .invalidInput("ADDRESS_TAKEN")), ((403, "{}"), .forbidden), ((503, "{}"), .network(retryable: true)),
    ])
    func refused(answer: (Int, String), expected: HaloError) async throws {
        await #expect(throws: expected) { try await ScriptedServer([answer]).roomState.addAddress(team) }
    }

    @Test("an address that can't be announced is taken back, unless it was there before")
    func rollback() async throws {
        let new = ScriptedServer([Self.ok, Self.none, (403, "{}"), Self.ok])
        await #expect(throws: HaloError.forbidden) { try await new.roomState.addAddress(team) }
        #expect(new.calls.last == "DELETE \(Self.directory)")
        let old = ScriptedServer([(409, "{}"), (200, #"{"room_id":"!r:hs.example"}"#), Self.none, (403, "{}")])
        await #expect(throws: HaloError.forbidden) { try await old.roomState.addAddress(team) }
        #expect(!old.calls.contains("DELETE \(Self.directory)"))
    }

    @Test("a removed address is unannounced first; one on another server stays in that server's directory")
    func remove() async throws {
        let main = ScriptedServer([(200, ##"{"alias":"#team:hs.example","alt_aliases":["#b:hs.example"]}"##), Self.ok, Self.ok])
        try await main.roomState.removeAddress(team)
        #expect(main.calls == ["GET \(Self.event)", "PUT \(Self.event)", "DELETE \(Self.directory)"])
        #expect(main.bodies[0]["alias"] == nil && main.bodies[0]["alt_aliases"] as? [String] == ["#b:hs.example"])

        let foreign = ScriptedServer([(200, ##"{"alt_aliases":["#x:other.org"]}"##), Self.ok])
        try await foreign.roomState.removeAddress(RoomAlias("#x:other.org"))
        #expect(foreign.calls.count == 2)

        // Offline is a failure, not an address that is gone; one that is gone already is no failure.
        let offline = ScriptedServer([Self.none, (503, "{}")])
        await #expect(throws: HaloError.network(retryable: true)) { try await offline.roomState.removeAddress(team) }
        try await ScriptedServer([Self.none, Self.none]).roomState.removeAddress(team)
    }

    @Test("a new main address leaves the old one announced")
    func main() async throws {
        let server = ScriptedServer([(200, ##"{"alias":"#main:hs.example","alt_aliases":["#team:hs.example","#c:hs.example"]}"##), Self.ok])
        try await server.roomState.setMainAddress(team)
        #expect(server.bodies[0]["alias"] as? String == "#team:hs.example")
        #expect(server.bodies[0]["alt_aliases"] as? [String] == ["#main:hs.example", "#c:hs.example"])
    }
}
