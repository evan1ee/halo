import FeatureHaloBadges
import FeatureTimeline
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloMatrixAdapter
import HaloPersistence
import SwiftUI

/// Halo Badge wiring (see `docs/ARCHITECTURE_RATIONALE.md`, ADR-0033): the service lives for the signed-in account, over the
/// Matrix session and the account's `halo.sqlite`, which holds the outbox of writes still on their way.
extension AppRoot {
    /// Builds the service when the account's database opens, then finishes any writes a previous run left.
    func attachHaloBadges(database: HaloDatabase, account: UserID, cipher: FieldCipher?) {
        let service = HaloBadgeService(transport: MatrixHaloBadgeTransport(session: matrixSession),
                                       outbox: HaloBadgeOutboxStore(database: database, account: account, cipher: cipher), identities: identityWatch, log: log)
        haloBadges = service
        Task { await service.resume() }
    }

    func detachHaloBadges() { haloBadges = nil }

    /// One room's badge pages. Nil while signed out or without a database.
    func makeHaloBadgeRoom(_ room: RoomID) -> HaloBadgeRoomViewModel? {
        guard let haloBadges else { return nil }
        let rooms = roomCoordinator, members = roomPort
        let environment = HaloBadgeRoomEnvironment(
            displayName: { user, room in
                let known = try? await members.members(room, limit: 500)  // best-effort: the ID's first part shows instead
                return known?.first { $0.userID == user.rawValue }?.displayName
            },
            roomName: { room in await rooms.rooms.first { $0.id == room }?.name },
            changes: {
                // The room's summary moves with new events (the award notice among them) and state; a slow tick catches
                // responses and revocations, which don't change it.
                AsyncStream { continuation in
                    let summaries = Task {
                        var last: RoomSummary?
                        for await all in await rooms.summaryChanges() {
                            let current = all.first { $0.id == room }
                            if current != last, last != nil { continuation.yield() }
                            last = current
                        }
                    }
                    let tick = Task {
                        while !Task.isCancelled {
                            try? await Task.sleep(for: .seconds(20))  // best-effort: cancellation ends the loop
                            continuation.yield()
                        }
                    }
                    continuation.onTermination = { _ in summaries.cancel(); tick.cancel() }
                }
            })
        return HaloBadgeRoomViewModel(service: haloBadges, room: room, environment: environment)
    }
}

extension AppRoot {
    /// The Badge Collection screen's view model. Nil while signed out or without a database.
    func makeHaloBadgeCollection() -> HaloBadgeCollectionViewModel? {
        guard let haloBadges else { return nil }
        let rooms = roomCoordinator, members = roomPort
        let environment = HaloBadgeCollectionEnvironment(
            rooms: { await rooms.rooms.filter { $0.membership == .joined }.map { HaloBadgeCollectionRoom(id: $0.id, name: $0.name ?? $0.id.rawValue) } },
            displayName: { user, room in
                let known = try? await members.members(room, limit: 500)  // best-effort: the ID's first part shows instead
                return known?.first { $0.userID == user.rawValue }?.displayName
            })
        return HaloBadgeCollectionViewModel(service: haloBadges, environment: environment)
    }
}

/// The Badge Collection, opened from "Services".
struct HaloBadgeCollectionScreen: View {
    @State private var model: HaloBadgeCollectionViewModel?
    let openRoom: @MainActor (RoomID) -> Void

    init(root: AppRoot, openRoom: @escaping @MainActor (RoomID) -> Void) {
        _model = State(initialValue: root.makeHaloBadgeCollection())
        self.openRoom = openRoom
    }

    var body: some View {
        if let model {
            HaloBadgeCollectionView(model: model, openRoom: openRoom)
        } else {
            ContentUnavailableView {
                Label { Text("Badges aren't available") } icon: { Image(systemName: "rosette") }
            } description: {
                Text("Unlock your device or sign in again to see your badges.")
            }
        }
    }
}

extension AppRoot {
    /// Yields when the room's summary moved: a new event, or a change of its state.
    static func roomChanges(_ room: RoomID, in rooms: RoomListCoordinator) -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                var last: RoomSummary?
                for await all in await rooms.summaryChanges() {
                    let current = all.first { $0.id == room }
                    if current != last, last != nil { continuation.yield() }
                    last = current
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// What a chat's timeline needs for badge notices: whether the award a notice names is a real anchored award of this
    /// room (a notice is only a hint anyone could send), and the way into the room's Badges page.
    func configureHaloBadges(_ model: TimelineViewModel, room: RoomID, openBadges: @escaping @MainActor () -> Void) {
        model.badges.me = signedInUser
        model.badges.open = openBadges
        guard let service = haloBadges else { return }
        model.badges.verify = { award in await service.isAward(award, in: room) }
        model.badges.changes = { [roomCoordinator] in Self.roomChanges(room, in: roomCoordinator) }
        model.badges.follow()
    }
}

/// A room's Badges page, pushed from Room info.
struct HaloBadgeScreen: View {
    @State private var model: HaloBadgeRoomViewModel?

    init(root: AppRoot, room: RoomID) { _model = State(initialValue: root.makeHaloBadgeRoom(room)) }

    var body: some View {
        if let model {
            HaloBadgeRoomView(model: model)
        } else {
            ContentUnavailableView {
                Label { Text("Badges aren't available") } icon: { Image(systemName: "rosette") }
            } description: {
                Text("Unlock your device or sign in again to see this room's badges.")
            }
        }
    }
}
