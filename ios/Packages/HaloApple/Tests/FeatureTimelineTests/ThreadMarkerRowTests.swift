import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("Threads in the chat: which rows say so")
struct ThreadMarkerRowTests {
    private func model(threadRoot: EventID? = nil) throws -> TimelineViewModel {
        TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: try RoomID("!r:x.org"), threadRoot: threadRoot),
            locale: Locale(identifier: "en_US"), timeZone: TimeZone(identifier: "UTC") ?? .gmt)
    }

    private func message(_ id: String, in root: String? = nil, summary: Int = 0, kind: TimelineEventKind? = nil) throws -> TimelineItem {
        TimelineItem(id: TimelineItemID(id), content: .event(TimelineEvent(
            eventID: try EventID("$\(id)"), sender: try UserID("@a:x.org"), senderName: "Ann", timestamp: Date(timeIntervalSince1970: 60),
            isOwn: false, kind: kind ?? .text(id, isEdited: false), threadRoot: try root.map { try EventID("$\($0)") }, threadReplies: summary)))
    }

    private func rows(_ model: TimelineViewModel, _ items: [TimelineItem], focus: EventID? = nil) -> [TimelineRow] {
        var snapshot = TimelineCoordinator.Snapshot(items: items, isPaginating: false, reachedStart: true, paginationError: nil)
        snapshot.focus = focus
        model.apply(.live(snapshot))
        if case .live(let rows, _, _, _) = model.content { return rows } else { return [] }
    }

    @Test("the root counts its replies, and each stretch of replies says once that it is in a thread")
    func marks() throws {
        let rows = rows(try model(), [
            try message("a"), try message("a1", in: "a"), try message("a2", in: "a"), try message("b"),
            try message("a3", in: "a"), try message("b1", in: "b"),
        ])
        #expect(rows.map(\.threadReplies) == [3, 0, 0, 1, 0, 0])
        #expect(rows.map(\.startsThreadStretch) == [false, true, false, false, true, true])
        #expect(rows[2].threadRoot == (try EventID("$a")))
    }

    @Test("a new reply updates the root's count although the root itself didn't change")
    func updates() throws {
        let model = try model()
        var items = [try message("a"), try message("a1", in: "a")]
        #expect(rows(model, items)[0].threadReplies == 1)
        items.append(try message("a2", in: "a"))
        #expect(rows(model, items)[0].threadReplies == 2)
        #expect(rows(model, [items[0]])[0].threadReplies == 0)
    }

    @Test("an excerpt trusts the summary where replies aren't loaded")
    func excerpt() throws {
        let a = try message("a", summary: 7)
        #expect(rows(try model(), [a], focus: try EventID("$a"))[0].threadReplies == 7)
        #expect(rows(try model(), [a])[0].threadReplies == 0)
    }

    @Test("inside a thread nothing is marked")
    func insideThread() throws {
        let rows = rows(try model(threadRoot: try EventID("$a")), [try message("a", summary: 1), try message("a1", in: "a")])
        #expect(rows.allSatisfy { $0.threadReplies == 0 && !$0.startsThreadStretch })
    }

    @Test("the root shows who replied when replies are loaded, and only its count when they aren't")
    func faces() throws {
        let loaded = rows(try model(), [try message("a"), try message("a1", in: "a"), try message("a2", in: "a")])
        #expect(loaded[0].threadFaces.map(\.name) == ["Ann"] && loaded[1].threadFaces.isEmpty)
        let excerpt = rows(try model(), [try message("a", summary: 7)], focus: try EventID("$a"))
        #expect(excerpt[0].threadReplies == 7 && excerpt[0].threadFaces.isEmpty)
    }

    @Test("a text bubble holds the way into its thread; a message without one has it below")
    func placement() throws {
        let root = rows(try model(), [try message("a"), try message("a1", in: "a")])
        #expect(root[0].holdsThreadRow(style: .filled, showsKlipyMedia: true) && root[0].holdsThreadRow(style: .solid, showsKlipyMedia: true))
        #expect(!root[0].holdsThreadRow(style: .bare, showsKlipyMedia: true), "text straight on the page")
        #expect(!root[1].holdsThreadRow(style: .filled, showsKlipyMedia: true), "no replies")
        let emoji = rows(try model(), [try message("🎉"), try message("e1", in: "🎉")])
        #expect(emoji[0].threadReplies == 1 && !emoji[0].holdsThreadRow(style: .filled, showsKlipyMedia: true))
    }

    @Test("a deleted message still says when it was sent")
    func deletedTime() throws {
        let row = try #require(rows(try model(), [try message("gone", kind: .redacted)]).first)
        #expect(row.style == .placeholder && row.time != nil)
    }
}
