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
    public struct Section: Identifiable, Equatable, Sendable {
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
        let rooms = await environment.rooms()
        let showsProgress = sections.isEmpty
        var foundByIndex: [Int: Section] = [:]
        var failed = 0
        let service = service
        let displayName = environment.displayName
        let maxConcurrency = 6

        enum LoadOutcome: Sendable {
            case skip
            case failed
            case loaded(index: Int, section: Section, names: [UserID: String])
        }

        await withTaskGroup(of: LoadOutcome.self) { group in
            var nextIndex = 0

            func enqueue(_ index: Int) {
                let room = rooms[index]
                group.addTask {
                    guard !Task.isCancelled else { return .skip }
                    guard await service.hasRecords(in: room.id) else { return .skip }
                    do {
                        let snapshot = try await service.snapshot(of: room.id)
                        let section = Section(room: room, pending: snapshot.pending, collected: snapshot.shelf.current)
                        guard !section.pending.isEmpty || !section.collected.isEmpty else { return .skip }
                        var names: [UserID: String] = [:]
                        for grant in section.pending where names[grant.issuer] == nil {
                            if let name = await displayName(grant.issuer, room.id) {
                                names[grant.issuer] = name
                            }
                        }
                        return .loaded(index: index, section: section, names: names)
                    } catch {
                        return .failed
                    }
                }
            }

            while nextIndex < min(maxConcurrency, rooms.count) {
                enqueue(nextIndex)
                nextIndex += 1
            }

            for await outcome in group {
                if Task.isCancelled {
                    group.cancelAll()
                    return
                }
                switch outcome {
                case .skip:
                    break
                case .failed:
                    failed += 1
                case .loaded(let index, let section, let names):
                    for (issuer, name) in names where issuerNames[section.room.id]?[issuer] == nil {
                        issuerNames[section.room.id, default: [:]][issuer] = name
                    }
                    foundByIndex[index] = section
                    if showsProgress {
                        let orderedFound = foundByIndex.keys.sorted().compactMap { foundByIndex[$0] }
                        sections = Self.ordered(orderedFound)
                    }
                }
                if nextIndex < rooms.count {
                    enqueue(nextIndex)
                    nextIndex += 1
                }
            }
        }

        let orderedFound = foundByIndex.keys.sorted().compactMap { foundByIndex[$0] }
        sections = Self.ordered(orderedFound)
        unreadableRooms = failed
        isLoading = false
    }

    /// Chats with an award to answer first; otherwise the chat list's order.
    private static func ordered(_ sections: [Section]) -> [Section] {
        sections.filter { !$0.pending.isEmpty } + sections.filter(\.pending.isEmpty)
    }
}
