import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomList

@MainActor
@Suite("ExplorePublicRoomsViewModel")
struct ExplorePublicRoomsViewModelTests {
    private func sampleRooms() throws -> [PublicRoomSummary] {
        [
            PublicRoomSummary(id: try RoomID("!1:hs.example"), name: "Swift Lounge", topic: "All things Swift", canonicalAlias: "#swift:hs.example", memberCount: 40),
            PublicRoomSummary(id: try RoomID("!2:hs.example"), name: "Matrix Chat", topic: "General talk", canonicalAlias: "#matrix:hs.example", memberCount: 100),
            PublicRoomSummary(id: try RoomID("!3:hs.example"), name: "SwiftUI Tips", topic: "UI patterns", memberCount: 12, joinRule: .askToJoin),
        ]
    }

    @Test("loads first page, paginates with deduplication, filters by search term, and selects previewAddress")
    func browseAndPaginate() async throws {
        let port = FakePublicRoomsPort(rooms: try sampleRooms(), pageSize: 2)
        var selected: [String] = []
        let model = ExplorePublicRoomsViewModel(port: port, ownServerName: "hs.example", onSelectRoom: { selected.append($0.previewAddress) })

        await model.load()
        #expect(model.hasLoaded && model.errorText == nil && model.rooms.count == 2)
        #expect(model.nextBatch == "2" && model.totalEstimate == 3)

        await model.loadMore()
        #expect(model.rooms.count == 3 && model.nextBatch == nil)

        model.select(model.rooms[0])
        model.select(model.rooms[2])
        #expect(selected == ["#swift:hs.example", "!3:hs.example"])

        model.searchTerm = "swift"
        await model.load()
        #expect(model.rooms.map(\.title) == ["Swift Lounge", "SwiftUI Tips"])
        #expect(model.nextBatch == nil)
    }

    @Test("supports federated server filter, validates server names, and surfaces errors")
    func serverAndErrors() async throws {
        let remote = [PublicRoomSummary(id: try RoomID("!r:matrix.org"), name: "Remote Room", canonicalAlias: "#remote:matrix.org", memberCount: 99)]
        let port = FakePublicRoomsPort(roomsByServer: [nil: try sampleRooms(), "matrix.org": remote])
        let model = ExplorePublicRoomsViewModel(port: port, ownServerName: "hs.example", onSelectRoom: { _ in })

        model.serverText = "matrix.org"
        await model.load()
        #expect(model.rooms == remote && port.queries.last?.server == "matrix.org")

        model.serverText = "bad/server"
        await model.load()
        #expect(model.errorText == "Enter a valid server name, like matrix.org.")

        model.serverText = ""
        port.fail(with: .forbidden)
        await model.load()
        #expect(model.errorText == "That server doesn't allow browsing its public rooms.")
    }
}
