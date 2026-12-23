import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

public struct HaloBadgeCollectionRoom: Sendable, Hashable {
    public let id: RoomID
    public let name: String

    public init(id: RoomID, name: String) {
        self.id = id
        self.name = name
    }
}

/// What the Badge Collection needs from the app besides `HaloBadgeService`.
public struct HaloBadgeCollectionEnvironment: Sendable {
    /// The joined chats, in the chat list's order.
    public var rooms: @Sendable () async -> [HaloBadgeCollectionRoom]
    public var displayName: @Sendable (UserID, RoomID) async -> String?

    public init(rooms: @escaping @Sendable () async -> [HaloBadgeCollectionRoom],
                displayName: @escaping @Sendable (UserID, RoomID) async -> String? = { _, _ in nil }) {
        self.rooms = rooms
        self.displayName = displayName
    }
}

/// The person's own badges from every chat: awards waiting for their answer and the ones they accepted. Read on demand from each
/// chat's Matrix events; nothing is cached across visits.
@MainActor @Observable
public final class HaloBadgeCollectionViewModel {
    /// One chat that has something for the person.
    public struct Section: Identifiable, Equatable {
        public let room: HaloBadgeCollectionRoom
        public let pending: [HaloBadgeGrant]
        public let collected: [HaloBadgeGrant]
        public var id: RoomID { room.id }
    }

    public private(set) var sections: [Section] = []
    /// True until the first pass over the chats ends; sections appear as they are read.
    public private(set) var isLoading = true
    /// Chats with badges that couldn't be read, so the collection never passes off a partial list as the whole one.
    public private(set) var unreadableRooms = 0
    private var issuerNames: [RoomID: [UserID: String]] = [:]

    private let service: HaloBadgeService
    private let environment: HaloBadgeCollectionEnvironment

    public init(service: HaloBadgeService, environment: HaloBadgeCollectionEnvironment) {
        self.service = service
        self.environment = environment
    }

    public func issuerName(_ grant: HaloBadgeGrant) -> String {
        issuerNames[grant.room]?[grant.issuer] ?? String(grant.issuer.rawValue.dropFirst().prefix { $0 != ":" })
    }

    public func load() async {
        await service.resume()
        var found: [Section] = []
        var failed = 0
        let showsProgress = sections.isEmpty
        for room in await environment.rooms() {
            if Task.isCancelled { return }
            guard await service.hasRecords(in: room.id) else { continue }
            do {
                let snapshot = try await service.snapshot(of: room.id)
                let section = Section(room: room, pending: snapshot.pending, collected: snapshot.shelf.current)
                guard !section.pending.isEmpty || !section.collected.isEmpty else { continue }
                for grant in section.pending where issuerNames[room.id]?[grant.issuer] == nil {
                    if let name = await environment.displayName(grant.issuer, room.id) { issuerNames[room.id, default: [:]][grant.issuer] = name }
                }
                found.append(section)
                // The first pass shows each chat as it arrives; a reload swaps the whole list at once so nothing jumps.
                if showsProgress { sections = Self.ordered(found) }
            } catch {
                failed += 1
            }
        }
        sections = Self.ordered(found)
        unreadableRooms = failed
        isLoading = false
    }

    /// Chats with an award to answer first; otherwise the chat list's order.
    private static func ordered(_ sections: [Section]) -> [Section] {
        sections.filter { !$0.pending.isEmpty } + sections.filter(\.pending.isEmpty)
    }
}
