import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// In-memory `PublicRoomsPort` supporting search term filtering, server scoping, and offset pagination.
public final class FakePublicRoomsPort: PublicRoomsPort {
    private struct State {
        var roomsByServer: [String?: [PublicRoomSummary]]
        var defaultPageSize: Int
        var error: HaloError?
        var queries: [PublicRoomsQuery] = []
    }

    private let state: Mutex<State>

    public init(rooms: [PublicRoomSummary] = [], pageSize: Int = 25) {
        state = Mutex(State(roomsByServer: [nil: rooms], defaultPageSize: pageSize))
    }

    public init(roomsByServer: [String?: [PublicRoomSummary]], pageSize: Int = 25) {
        state = Mutex(State(roomsByServer: roomsByServer, defaultPageSize: pageSize))
    }

    public func fail(with error: HaloError?) {
        state.withLock { $0.error = error }
    }

    public var queries: [PublicRoomsQuery] {
        state.withLock { $0.queries }
    }

    public func listPublicRooms(_ query: PublicRoomsQuery) async throws(HaloError) -> PublicRoomsPage {
        let server = try PublicRoomsQuery.validatedServer(query.server)
        let normalized = PublicRoomsQuery(searchTerm: query.searchTerm, server: server, since: query.since, limit: query.limit)
        let snapshot = state.withLock { state -> (error: HaloError?, rooms: [PublicRoomSummary], pageSize: Int) in
            state.queries.append(normalized)
            return (state.error, state.roomsByServer[server] ?? state.roomsByServer[nil] ?? [], state.defaultPageSize)
        }
        if let error = snapshot.error { throw error }

        let needle = query.searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = needle.isEmpty ? snapshot.rooms : snapshot.rooms.filter { room in
            room.title.lowercased().contains(needle)
                || (room.topic?.lowercased().contains(needle) ?? false)
                || (room.canonicalAlias?.lowercased().contains(needle) ?? false)
        }
        let offset = query.since.flatMap(Int.init) ?? 0
        let size = max(1, min(query.limit, snapshot.pageSize))
        let safeOffset = max(0, min(offset, filtered.count))
        let end = min(safeOffset + size, filtered.count)
        let slice = Array(filtered[safeOffset..<end])
        let next = end < filtered.count ? String(end) : nil
        return PublicRoomsPage(rooms: slice, nextBatch: next, totalEstimate: filtered.count)
    }
}
