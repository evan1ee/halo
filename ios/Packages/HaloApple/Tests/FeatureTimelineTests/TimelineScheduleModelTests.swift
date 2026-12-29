import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@Suite("Scheduling a message from a chat")
@MainActor
struct TimelineScheduleModelTests {
    /// 2027-01-15 12:00 in Berlin.
    private let noon = Date(timeIntervalSince1970: 1_800_010_800)
    private let server = FakeScheduledSendServer(), store = FakeScheduledMessages()
    private let room: RoomID

    init() throws { room = try RoomID("!r:x.org") }

    private func model(thread: EventID? = nil) async -> TimelineViewModel {
        let noon = noon
        let coordinator = ScheduledSendCoordinator(now: { noon }, sleep: { _ in throw CancellationError() })
        await coordinator.attach(store: store, port: server, environment: .init(markUnread: { _ in }))
        await coordinator.refresh()
        let model = TimelineViewModel(
            coordinator: TimelineCoordinator(port: FakeTimelinePort(), room: room, threadRoot: thread), room: room, now: { noon },
            dependencies: TimelineDependencies(
                ownUserID: nil, preferences: nil, customEffects: nil, linkPreviews: nil, sendsTypingNotices: { false }, makeReport: nil, forwarder: nil,
                loadForwardTargets: nil, reminders: nil, scheduling: .init(coordinator: coordinator, isEncryptedGroup: { true }), transcripts: nil, translations: nil, stickers: nil, emojiStatuses: nil,
                encryption: nil))
        return model
    }

    @Test("only text, only in the chat itself, only where the server takes it")
    func offered() async throws {
        let model = await model()
        #expect(!model.canSchedule, "nothing written")
        model.composer.draft = "Good morning"
        #expect(model.canSchedule)
        model.composer.pendingFiles = [OutgoingFile(filename: "a.pdf", mimeType: "application/pdf")]
        #expect(!model.canSchedule)

        let thread = await self.model(thread: try EventID("$root"))
        thread.composer.draft = "Hi"
        #expect(!thread.canSchedule)

        server.setLimits(nil)
        let unsupported = await self.model()
        unsupported.composer.draft = "Hi"
        #expect(!unsupported.canSchedule)
    }

    @Test("the text leaves the message field once it is scheduled, with its reply and mentions")
    func schedules() async throws {
        let model = await model(), bob = Mention(user: try UserID("@bob:x.org"), name: "Bob")
        model.composer.draft = "Hi @Bob"
        model.composer.pendingMentions = [bob]
        var row = TimelineRow(id: "1", style: .message, sender: "Ann", text: "?", eventID: try EventID("$q"))
        row.senderID = "@ann:x.org"
        model.composer.replyingTo = row
        await model.schedule(at: noon.addingTimeInterval(3_600))
        let sent = try #require(server.scheduled.first)
        #expect(sent.text == "Hi @Bob" && sent.mentions == [bob] && sent.replyTo?.rawValue == "$q" && sent.replyToSender?.rawValue == "@ann:x.org")
        #expect(model.composer.draft.isEmpty && model.composer.replyingTo == nil && model.composer.pendingMentions.isEmpty)
        #expect(model.scheduling.messages.count == 1)
        if case .scheduled = model.scheduling.notice {} else { Issue.record("expected scheduled, got \(String(describing: model.scheduling.notice))") }
    }

    @Test("a refused message stays in the message field with the reason; a lost answer is not called scheduled")
    func problems() async throws {
        let model = await model()
        model.composer.draft = "Hi"
        server.answer(.refuse(.forbidden))
        await model.schedule(at: noon.addingTimeInterval(3_600))
        #expect(model.composer.draft == "Hi" && model.composer.sendError != nil && model.scheduling.messages.isEmpty)
        server.answer(.lost)
        await model.schedule(at: noon.addingTimeInterval(3_600))
        #expect(model.composer.draft.isEmpty && model.scheduling.notice == .unconfirmed && model.scheduling.messages.count == 1)
    }

    @Test("editing cancels first and never overwrites what is being written")
    func edits() async throws {
        let model = await model()
        model.composer.draft = "First"
        await model.schedule(at: noon.addingTimeInterval(3_600))
        let message = try #require(model.scheduling.messages.first)
        model.composer.draft = "Second"
        await model.editScheduled(message)
        #expect(model.scheduling.notice == .composerInUse && server.waitingIDs == ["d1"] && model.composer.draft == "Second")
        model.composer.draft = ""
        server.setOffline(true)
        await model.editScheduled(message)
        #expect(model.composer.draft.isEmpty && model.scheduling.messages == [message], "still going to be sent: no second copy")
        server.setOffline(false)
        await model.editScheduled(message)
        #expect(model.composer.draft == "First" && server.waitingIDs.isEmpty && model.scheduling.messages.isEmpty)
    }

    @Test("too late to cancel says so, and gives the text no second life")
    func tooLate() async throws {
        let model = await model()
        model.composer.draft = "Hi"
        await model.schedule(at: noon.addingTimeInterval(3_600))
        server.send("d1")
        await model.editScheduled(try #require(model.scheduling.messages.first))
        #expect(model.scheduling.notice == .alreadySent && model.composer.draft.isEmpty && model.scheduling.messages.isEmpty)
    }

    @Test("times beyond the server's limit aren't offered")
    func times() async throws {
        server.setLimits(ScheduledSendLimits(maximumDelay: 7_200, maximumWaiting: 10))
        let model = await model()
        #expect(model.scheduling.times.map(\.time) == [.inOneHour])
        let range = model.scheduling.pickableDates
        #expect(range.lowerBound > noon.addingTimeInterval(60) && range.upperBound < noon.addingTimeInterval(7_200))
        #expect(range.contains(model.scheduling.suggestedDate))
    }
}
