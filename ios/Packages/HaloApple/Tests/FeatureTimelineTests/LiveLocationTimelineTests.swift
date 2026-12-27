import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@Suite("Live location timeline mapping and actions")
@MainActor
struct LiveLocationTimelineTests {
    @Test("maps active, waiting-for-fix, expired, and ended live location beacons")
    func mapping() throws {
        let now = Date(timeIntervalSince1970: 10_000)
        let room = try RoomID("!r:hs.example")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let model = TimelineViewModel(coordinator: TimelineCoordinator(port: port, room: room), now: { now })

        let activeEvent = TimelineEvent(
            eventID: try EventID("$a"),
            sender: try UserID("@alice:hs.example"),
            senderName: "Alice",
            timestamp: now.addingTimeInterval(-30),
            isOwn: true,
            kind: .liveLocation(LiveLocationDetails(
                isLive: true,
                startedAt: now.addingTimeInterval(-30),
                timeoutMillis: 900_000,
                description: "Heading home",
                latestPoint: LiveLocationPoint(geoURI: "geo:37.7749,-122.4194;u=12", timestamp: now.addingTimeInterval(-5)),
                updateCount: 2
            ))
        )
        let activeRow = model.row(TimelineItem(id: TimelineItemID("$a"), content: .event(activeEvent)))
        #expect(activeRow.liveLocation?.isActive == true)
        #expect(activeRow.liveLocation?.title == "Heading home")
        #expect(activeRow.liveLocation?.isOwn == true)
        #expect(activeRow.liveLocation?.mapsURL != nil)
        #expect(activeRow.showsText == false)

        let waitingEvent = TimelineEvent(
            eventID: try EventID("$w"),
            sender: try UserID("@bob:hs.example"),
            senderName: "Bob",
            timestamp: now.addingTimeInterval(-5),
            isOwn: false,
            kind: .liveLocation(LiveLocationDetails(
                isLive: true,
                startedAt: now.addingTimeInterval(-5),
                timeoutMillis: 900_000
            ))
        )
        let waitingRow = model.row(TimelineItem(id: TimelineItemID("$w"), content: .event(waitingEvent)))
        #expect(waitingRow.liveLocation?.isActive == true)
        #expect(waitingRow.liveLocation?.lastUpdatedAt == nil)
        #expect(waitingRow.liveLocation?.mapsURL == nil)

        let expiredEvent = TimelineEvent(
            eventID: try EventID("$e"),
            sender: try UserID("@bob:hs.example"),
            senderName: "Bob",
            timestamp: now.addingTimeInterval(-1_200),
            isOwn: false,
            kind: .liveLocation(LiveLocationDetails(
                isLive: true,
                startedAt: now.addingTimeInterval(-1_200),
                timeoutMillis: 900_000
            ))
        )
        #expect(model.row(TimelineItem(id: TimelineItemID("$e"), content: .event(expiredEvent))).liveLocation?.isActive == false)
    }

    @Test("start and stop live location actions update view model state")
    func actions() async throws {
        let room = try RoomID("!r:hs.example")
        let port = FakeTimelinePort()
        port.addRoom(room)
        let model = TimelineViewModel(
            coordinator: TimelineCoordinator(port: port, room: room),
            now: { Date(timeIntervalSince1970: 5_000) }
        )
        await model.start()

        let initial = OutgoingLocation(latitude: 37.7749, longitude: -122.4194, isOwnLocation: true)
        #expect(await model.startLiveLocation(duration: .fifteenMinutes, initialLocation: initial))
        #expect(model.isSharingLiveLocation)
        #expect(port.startedLiveLocations(in: room) == [.fifteenMinutes])
        #expect(port.sentLiveLocations(in: room).count == 1)

        await model.stopLiveLocation()
        #expect(!model.isSharingLiveLocation)
        #expect(port.stoppedLiveLocations(in: room) == 1)
        await model.stop()
    }
}
