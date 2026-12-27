import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Browses and searches public rooms via `PublicRoomsPort` with optional federated server selection and pagination.
@MainActor @Observable
public final class ExplorePublicRoomsViewModel: Identifiable {
    public let id = UUID()
    public var searchTerm = ""
    public var serverText = ""
    public let ownServerName: String?

    public private(set) var rooms: [PublicRoomSummary] = []
    public private(set) var nextBatch: String?
    public private(set) var totalEstimate: Int?
    public private(set) var isLoading = false
    public private(set) var isLoadingMore = false
    public private(set) var hasLoaded = false
    public private(set) var errorText: String?

    @ObservationIgnored private let port: any PublicRoomsPort
    @ObservationIgnored private let loadAvatar: (@MainActor (MediaRef) async -> Data?)?
    @ObservationIgnored private let onSelectRoom: @MainActor (PublicRoomSummary) -> Void
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var activeQuery = PublicRoomsQuery()

    public init(
        port: any PublicRoomsPort,
        ownServerName: String? = nil,
        avatar: (@MainActor (MediaRef) async -> Data?)? = nil,
        onSelectRoom: @escaping @MainActor (PublicRoomSummary) -> Void
    ) {
        self.port = port
        self.ownServerName = ownServerName
        self.loadAvatar = avatar
        self.onSelectRoom = onSelectRoom
    }

    public func load() async {
        let server: String?
        do throws(HaloError) {
            server = try PublicRoomsQuery.validatedServer(serverText)
        } catch {
            errorText = HaloErrorCopy.message(for: error, during: .browsePublicRooms)
            return
        }

        generation += 1
        let currentGeneration = generation
        let query = PublicRoomsQuery(
            searchTerm: searchTerm.trimmingCharacters(in: .whitespacesAndNewlines),
            server: server,
            since: nil,
            limit: 25
        )
        activeQuery = query
        isLoading = true
        isLoadingMore = false
        errorText = nil
        defer {
            if currentGeneration == generation {
                isLoading = false
            }
        }

        do throws(HaloError) {
            let page = try await port.listPublicRooms(query)
            guard currentGeneration == generation else { return }
            var seen: Set<RoomID> = []
            rooms = page.rooms.filter { seen.insert($0.id).inserted }
            nextBatch = page.nextBatch
            totalEstimate = page.totalEstimate
            hasLoaded = true
            errorText = nil
        } catch {
            guard currentGeneration == generation else { return }
            errorText = HaloErrorCopy.message(for: error, during: .browsePublicRooms)
            hasLoaded = true
        }
    }

    public func loadMore() async {
        guard !isLoading, !isLoadingMore, let since = nextBatch else { return }
        let currentGeneration = generation
        isLoadingMore = true
        errorText = nil
        defer {
            if currentGeneration == generation {
                isLoadingMore = false
            }
        }

        let query = PublicRoomsQuery(
            searchTerm: activeQuery.searchTerm,
            server: activeQuery.server,
            since: since,
            limit: activeQuery.limit
        )
        do throws(HaloError) {
            let page = try await port.listPublicRooms(query)
            guard currentGeneration == generation else { return }
            var seen = Set(rooms.map(\.id))
            rooms.append(contentsOf: page.rooms.filter { seen.insert($0.id).inserted })
            nextBatch = page.nextBatch
            totalEstimate = page.totalEstimate ?? totalEstimate
        } catch {
            guard currentGeneration == generation else { return }
            errorText = HaloErrorCopy.message(for: error, during: .browsePublicRooms)
        }
    }

    public func select(_ room: PublicRoomSummary) {
        onSelectRoom(room)
    }

    public func avatarData(_ ref: MediaRef) async -> Data? {
        await loadAvatar?(ref)
    }
}
