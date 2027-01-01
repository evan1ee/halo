import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("Thread markers: how many replies a message has in its thread")
struct ThreadMarkersTests {
    private func item(
        _ id: String?, root: String? = nil, kind: TimelineEventKind = .text("hi", isEdited: false), eventType: String? = nil, summary: Int = 0
    ) throws -> TimelineItem {
        TimelineItem(id: TimelineItemID(id ?? "local"), content: .event(TimelineEvent(
            eventID: try id.map { try EventID("$\($0)") }, sender: try UserID("@mia:example.org"), senderName: "Mia",
            timestamp: Date(timeIntervalSince1970: 1_000), isOwn: id == nil, kind: kind, sendState: id == nil ? .sending : .sent,
            eventType: eventType, threadRoot: try root.map { try EventID("$\($0)") }, threadReplies: summary)))
    }

    @Test("replies are counted per thread; messages outside threads have none")
    func countsPerThread() throws {
        let markers = ThreadMarkers(items: [
            try item("a"), try item("b"), try item("a1", root: "a"), try item("b1", root: "b"), try item("a2", root: "a"), try item("c"),
        ], reachesNewest: true)
        #expect(markers.replies(to: try EventID("$a")) == 2)
        #expect(markers.replies(to: try EventID("$b")) == 1)
        #expect(markers.replies(to: try EventID("$c")) == 0)
        #expect(markers.replies(to: try EventID("$a1")) == 0)
    }

    @Test("a reply on its way, a deleted one and events without a row don't count")
    func leavesOutWhatIsNoReply() throws {
        let markers = ThreadMarkers(items: [
            try item("a"),
            try item(nil, root: "a"),
            try item("gone", root: "a", kind: .redacted),
            try item("update", root: "a", eventType: InteractiveCodec.updateEventType),
            try item("coin", root: "a", eventType: CoinDiscoveryMarker.protocolID + ".transfer"),
        ], reachesNewest: true)
        #expect(markers.replies(to: try EventID("$a")) == 0)
    }

    @Test("in the live chat the loaded replies count, whatever the SDK's summary says")
    func liveIgnoresTheSummary() throws {
        let items = [try item("a", summary: 1), try item("a1", root: "a"), try item("a2", root: "a"), try item("b", summary: 4)]
        let markers = ThreadMarkers(items: items, reachesNewest: true)
        #expect(markers.replies(to: try EventID("$a")) == 2)
        #expect(markers.replies(to: try EventID("$b")) == 0, "its replies were deleted since")
    }

    @Test("an excerpt takes the larger of the summary and the loaded replies, never their sum")
    func excerpt() throws {
        let items = [
            try item("a", summary: 5), try item("a1", root: "a"), try item("a2", root: "a"),
            try item("b", summary: 1), try item("b1", root: "b"), try item("b2", root: "b"),
        ]
        let markers = ThreadMarkers(items: items, reachesNewest: false)
        #expect(markers.replies(to: try EventID("$a")) == 5)
        #expect(markers.replies(to: try EventID("$b")) == 2)
    }

    @Test("who replied is told once each, the latest first; deleted replies name nobody")
    func repliers() throws {
        func reply(_ id: String, by user: String, kind: TimelineEventKind = .text("hi", isEdited: false)) throws -> TimelineItem {
            TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
                eventID: try EventID("$\(id)"), sender: try UserID("@\(user):x.org"), senderName: user, timestamp: Date(timeIntervalSince1970: 1_000),
                isOwn: false, kind: kind, threadRoot: try EventID("$a"))))
        }
        let markers = ThreadMarkers(items: [
            try item("a"), try reply("1", by: "ann"), try reply("2", by: "ben"), try reply("3", by: "cy"), try reply("4", by: "ann"),
            try reply("5", by: "dee", kind: .redacted),
        ], reachesNewest: true)
        #expect(markers.repliers(to: try EventID("$a"), limit: 3).map(\.name) == ["ann", "cy", "ben"])
        #expect(markers.repliers(to: try EventID("$a"), limit: 2).count == 2)
        #expect(ThreadMarkers(items: [try item("a", summary: 4)], reachesNewest: false).repliers(to: try EventID("$a"), limit: 3).isEmpty, "a count alone names nobody")
    }
}
