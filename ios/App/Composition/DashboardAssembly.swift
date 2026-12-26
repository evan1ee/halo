import HaloApplication
import HaloDomain
import HaloFoundation

extension AppRoot {
    /// What is still open in one chat. It only reads: the account's index for lists, expenses and cards, the chat's own events for
    /// polls, and the Badge service. Nil while signed out.
    func roomDashboard(for room: RoomID) -> RoomDashboardModel? {
        guard let me = signedInUser else { return nil }
        return roomDashboards.model(for: room, me: me) {
            RoomDashboardModel(room: room, me: me, sources: RoomDashboardSources(
                index: { [weak self] in self?.listIndex },
                repairer: search,
                openPolls: { [roomPort] () throws(HaloError) in try await roomPort.openPolls(in: room) },
                badges: { [weak self] in
                    // The index opens last: without a Badge service by then, the account's database couldn't be read.
                    guard let self, haloBadges != nil || listIndex != nil else { return nil }
                    let service = haloBadges
                    return { () throws(HaloError) in
                        guard let service else { throw .storage(.unavailable) }
                        guard await service.hasRecords(in: room) else { return nil }
                        let snapshot = try await service.snapshot(of: room)
                        return HaloBadgeGrants(visible: snapshot.visibleGrants, members: snapshot.members)
                    }
                },
                indexChanges: { [search] in Self.cardChanges(search) },
                roomChanges: { [roomCoordinator] in Self.roomChanges(room, in: roomCoordinator) }))
        }
    }
}
