import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomDetails

@MainActor
@Suite("Changing a chat's addresses")
struct RoomAddressesModelTests {
    private let port = FakeRoomAdminPort()
    private let model: RoomAddressesModel

    init() throws { model = RoomAddressesModel(port: port, room: try RoomID("!r:x.org"), server: "x.org") }

    private func alias(_ name: String) throws -> RoomAlias { try RoomAlias("#\(name):x.org") }
    private var addresses: RoomAddresses? { if case .loaded(let addresses) = model.content { addresses } else { nil } }

    @Test("add, choose the main one, remove: the list is what the server has after each")
    func changes() async throws {
        await model.load()
        #expect(addresses?.entries.isEmpty == true)
        #expect(await model.add("team"))
        #expect(addresses?.main == (try alias("team")))
        #expect(await model.add("#crew:x.org"))
        await model.makeMain(try alias("crew"))
        #expect(addresses?.entries.map(\.alias) == [try alias("crew"), try alias("team")])
        await model.remove(try alias("crew"))
        #expect(addresses?.entries.map(\.alias) == [try alias("team")] && addresses?.main == nil)
        #expect(model.error == nil && model.change == nil)
    }

    @Test("an address that is taken, wrong or elsewhere is explained, and only a valid one is sent", arguments: [
        ("team", HaloError.invalidInput("ADDRESS_TAKEN"), "taken"), ("my team", nil, "spaces"), ("team:other.org", nil, "your own server"),
    ] as [(String, HaloError?, String)])
    func explained(typed: String, answer: HaloError?, words: String) async {
        await model.load()
        port.failWrites(with: answer)
        #expect(!(await model.add(typed)))
        #expect(model.error?.contains(words) == true, "\(model.error ?? "nothing")")
        #expect(addresses?.entries.isEmpty == true)
    }

    @Test("a list that can't be read is an error, not a chat without addresses")
    func unreadable() async {
        port.fail(with: .network(retryable: true))
        await model.load()
        guard case .failed = model.content else { Issue.record("expected a failure"); return }
    }
}
