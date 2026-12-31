@testable import FeatureRoomList
import HaloDomain
import HaloFoundation
import Testing

@Suite("Favourite faces above the sidebar's list")
struct SidebarFacesTests {
    private func row(_ id: String, favourite: Bool = false, invite: Bool = false) throws -> RoomListViewModel.Row {
        RoomListViewModel.Row(id: try RoomID("!\(id):example.org"), name: id, isInvite: invite, isFavourite: favourite)
    }

    private func split(_ rows: [RoomListViewModel.Row], isSidebar: Bool = true, isSearching: Bool = false, filter: RoomListFilter = .all)
        -> (faces: [String], rows: [String]) {
        let result = SidebarFaces.split(rows, isSidebar: isSidebar, isSearching: isSearching, filter: filter)
        return (result.faces.map(\.name), result.rows.map(\.name))
    }

    @Test("a favourite is a face and leaves the list, so no chat shows twice")
    func favouritesBecomeFaces() throws {
        let result = split([try row("a", favourite: true), try row("b"), try row("c", favourite: true)])
        #expect(result.faces == ["a", "c"])
        #expect(result.rows == ["b"])
    }

    @Test("favourites past the limit stay in the list")
    func limit() throws {
        let rows = try (0..<SidebarFaces.limit + 2).map { try row("\($0)", favourite: true) }
        let result = split(rows)
        #expect(result.faces.count == SidebarFaces.limit)
        #expect(result.rows == rows.suffix(2).map(\.name))
    }

    @Test("an iPhone, a search and a chosen filter list every chat as a row")
    func rowsOnly() throws {
        let rows = [try row("a", favourite: true), try row("b")]
        for result in [split(rows, isSidebar: false), split(rows, isSearching: true), split(rows, filter: .favourites)] {
            #expect(result.faces.isEmpty)
            #expect(result.rows == ["a", "b"])
        }
    }

    @Test("an invitation keeps its row, where it is accepted or declined")
    func invitesStayRows() throws {
        let rows = [try row("a", favourite: true, invite: true)]
        #expect(split(rows).rows == ["a"])
    }
}
