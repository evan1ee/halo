import Foundation
import HaloApplication
import HaloCardRendering
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import FeatureCards

private final class Counter: Sendable {
    private let value = Mutex(0)
    func next() -> Int { value.withLock { $0 += 1; return $0 } }
}

/// The Card Designer, Collection and Detail view models over the fakes (CARDS FR-C1, FR-C2, FR-C4).
@MainActor
@Suite("Cards view models (M25)")
struct FeatureCardsTests {
    let alice = CardFixtures.alice, bob = CardFixtures.bob, room = CardFixtures.room
    /// 1_000 s after 1970; the fixtures' cards were issued at 500 s.
    let clock = Date(timeIntervalSince1970: 1_000)

    func coordinator(sender: FakeInteractiveSendPort = FakeInteractiveSendPort(), index: FakeCardIndex = FakeCardIndex()) -> CardCoordinator {
        let counter = Counter()
        return CardCoordinator(sender: sender, index: index, makeOpID: { "op-00000\(counter.next())" }, now: { Date(timeIntervalSince1970: 1_000) })
    }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600) ?? .gmt
        return calendar
    }

    // MARK: Designer

    func designer(sender: FakeInteractiveSendPort = FakeInteractiveSendPort(), direct: Bool = true,
                  people: [CardRecipient]? = nil) -> CardDesignerViewModel {
        let recipients = people ?? [CardRecipient(id: bob, name: "Bob")]
        return CardDesignerViewModel(coordinator: coordinator(sender: sender), me: alice, room: room,
                                     loadContext: { CardRoomContext(recipients: recipients, isDirect: direct, isEncrypted: false) },
                                     now: { clock }, calendar: calendar)
    }

    @Test("designer: a direct chat presets the other person; a template fills the fields; the preview follows")
    func designerTemplate() async throws {
        let model = designer()
        await model.load()
        #expect(model.recipient?.id == bob && !model.picksRecipient)
        let template = try #require(CardTemplate.template(id: "movie_night"))
        model.select(template)
        #expect(model.title == "Movie night" && model.category == .experience && model.artwork == .midnight && model.emoji == "🎬")
        #expect(model.preview.title == "Movie night" && model.preview.recipient == "Bob" && model.preview.status == .issued)
        model.title = ""
        #expect(!model.canSend)
        #expect(model.isEncryptionNoticeShown, "the context says the room isn't encrypted")
    }

    @Test("designer: in a group the person picks the recipient; Send needs one")
    func designerGroupRecipient() async {
        let carol = try! UserID("@carol:x.org")  // swiftlint:disable:this force_try
        let model = designer(direct: false, people: [CardRecipient(id: bob, name: "Bob"), CardRecipient(id: carol, name: "Carol")])
        await model.load()
        #expect(model.picksRecipient && model.recipient == nil)
        model.title = "Coffee"
        #expect(!model.canSend)
        model.recipient = model.context?.recipients.last
        #expect(model.canSend)
    }

    @Test("designer: limits show messages and block Send; one emoji at most")
    func designerValidation() async {
        let model = designer()
        await model.load()
        model.title = String(repeating: "x", count: 81)
        #expect(model.titleMessage != nil && !model.canSend)
        model.title = String(repeating: "x", count: 80)
        #expect(model.titleMessage == nil && model.canSend)
        model.cardDescription = String(repeating: "y", count: 501)
        #expect(model.descriptionMessage != nil && !model.canSend)
        model.emoji = "🎁🎉"
        #expect(model.emoji == "🎉")
    }

    @Test("designer: the expiry is the end of the chosen day in the person's time zone, today at the earliest")
    func designerExpiry() async throws {
        let model = designer()
        #expect(model.expiresAt == nil)
        model.hasExpiry = true
        model.expiryDay = Date(timeIntervalSince1970: 1_000 + 86_400)  // 2 Jan 1970 08:16 UTC+8
        let expiry = try #require(model.expiresAt)
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: expiry)
        #expect(parts.day == 2 && parts.hour == 23 && parts.minute == 59 && parts.second == 59)
        #expect(calendar.startOfDay(for: clock) == model.expiryRange.lowerBound)
    }

    @Test("designer: expiry presets turn expiry on, set the target day, and report active preset")
    func designerExpiryPresets() throws {
        let model = designer()
        #expect(model.activeExpiryPreset == nil)
        model.apply(expiryPreset: .oneWeek)
        #expect(model.hasExpiry && model.activeExpiryPreset == .oneWeek)
        let weekDay = calendar.dateComponents([.year, .month, .day], from: model.expiryDay)
        #expect(weekDay.year == 1970 && weekDay.month == 1 && weekDay.day == 8)
        model.apply(expiryPreset: .oneMonth)
        #expect(model.activeExpiryPreset == .oneMonth)
        let monthDay = calendar.dateComponents([.year, .month, .day], from: model.expiryDay)
        #expect(monthDay.year == 1970 && monthDay.month == 2 && monthDay.day == 1)
        model.apply(expiryPreset: .threeMonths)
        #expect(model.activeExpiryPreset == .threeMonths)
        model.title = "  Coffee  "
        #expect(model.titleCharacterCount == 6)
        model.cardDescription = "  Anytime  "
        #expect(model.descriptionCharacterCount == 7)
    }

    @Test("designer: Send queues the root in the chat, mentioning the recipient, with the English template values")
    func designerSend() async throws {
        let sender = FakeInteractiveSendPort()
        let model = designer(sender: sender)
        await model.load()
        model.select(try #require(CardTemplate.template(id: "breakfast_in_bed")))
        #expect(await model.send())
        let sent = try #require(sender.sent(in: room).first)
        #expect(sent.role == .root && sent.mentions == [bob])
        #expect(sent.body.contains("Breakfast in bed"))
        #expect(model.error == nil && !model.isSending)
    }

    @Test("designer: a failed send keeps the card and says why")
    func designerFailure() async {
        let sender = FakeInteractiveSendPort()
        let model = designer(sender: sender)
        await model.load()
        model.title = "Coffee"
        sender.failNextSend(with: .network(retryable: true))
        #expect(!(await model.send()))
        #expect(model.error != nil && model.title == "Coffee")
        #expect(await model.send(), "the second try goes through")
    }

    // MARK: Collection

    func collectionModel(index: FakeCardIndex, reminders: FakeLocalReminders = FakeLocalReminders(), sender: FakeInteractiveSendPort = FakeInteractiveSendPort(),
                         changes: @escaping @MainActor @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } }) -> CardCollectionViewModel {
        let model = CardCollectionViewModel(coordinator: coordinator(sender: sender, index: index), me: bob,
                                            environment: .init(displayName: { user, _ in user == CardFixtures.alice ? "Alex" : nil }, changes: changes, reminders: reminders),
                                            now: { Date(timeIntervalSince1970: 1_000) })
        return model
    }

    func fill(_ index: FakeCardIndex) throws {
        let issued = try CardFixtures.root(id: "$issued", at: 500_000, title: "Issued")
        let accepted = try CardFixtures.root(id: "$accepted", at: 400_000, title: "Accepted", expiresAt: 1_000_000 + 3 * 86_400_000)
        index.add(issued, in: room)
        index.add(accepted, in: room)
        index.add(try CardFixtures.step(.accept, on: accepted, by: bob, at: 410_000, opID: "op-accepted-1"), in: room)
        let given = try CardFixtures.root(id: "$given", at: 300_000, issuer: bob, recipient: alice, title: "Given")
        index.add(given, in: room)
    }

    @Test("collection: loads every card, puts the waiting ones first on each side, shows names, schedules reminders")
    func collectionLoad() async throws {
        let index = FakeCardIndex(), reminders = FakeLocalReminders()
        try fill(index)
        let model = collectionModel(index: index, reminders: reminders)
        #expect(model.content == .loading)
        await model.load()
        #expect(model.content == .loaded && model.cards.count == 3)
        #expect(model.sections.map(\.group) == [.waitingForMe, .ready])
        #expect(model.sections.map { $0.cards.map(\.id.rawValue) } == [["$issued"], ["$accepted"]])
        let waiting = try #require(model.sections.first?.cards.first)
        #expect(model.waitingLine(waiting).hasPrefix("From Alex · "))
        model.filter = .used
        #expect(model.sections.isEmpty)
        model.filter = .current
        model.side = .sent
        #expect(model.sections.map(\.group) == [.waitingForOther] && model.sections.first?.cards.map(\.id.rawValue) == ["$given"])
        #expect(model.waiting(.received) == 1, "the issued card waits for Bob to accept or decline")
        #expect(model.waiting(.sent) == 0)
        #expect(model.name(of: alice) == "Alex" && model.name(of: bob) == "You")
        #expect(reminders.latest(.card)?.map(\.identifier) == ["card-expiry:$accepted"])
    }

    @Test("collection: a locked phone shows the calm state, then loads after unlock; other failures say so")
    func collectionLocked() async throws {
        let index = FakeCardIndex()
        try fill(index)
        let model = collectionModel(index: index)
        index.fail(with: .storage(.unavailable))
        await model.load()
        #expect(model.content == .locked)
        index.fail(with: nil)
        await model.refresh()
        #expect(model.content == .loaded && model.cards.count == 3)
        index.fail(with: .network(retryable: true))
        await model.refresh()
        if case .failed = model.content {} else { Issue.record("expected failed, got \(model.content)") }
    }

    @Test("collection: it reloads each time the app says the index changed")
    func collectionRefreshOnWrite() async throws {
        let index = FakeCardIndex()
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let model = collectionModel(index: index, changes: { stream })
        let running = Task { await model.run() }
        while model.content == .loading { await Task.yield() }
        #expect(model.cards.isEmpty)
        try fill(index)
        continuation.yield()
        while model.cards.isEmpty { await Task.yield() }
        #expect(model.cards.count == 3)
        continuation.finish()
        await running.value
    }

    @Test("collection: a waiting card is answered in place, then waits no more")
    func collectionAnswersInPlace() async throws {
        let index = FakeCardIndex(), sender = FakeInteractiveSendPort()
        try fill(index)
        let model = collectionModel(index: index, sender: sender)
        await model.load()
        let waiting = try #require(model.sections.first { $0.group == .waitingForMe }?.cards.first)
        let steps = model.detail(waiting)
        #expect(steps.plan.items == [.operation(.accept, .primary), .operation(.reject, .destructive)])
        await steps.perform(.accept)
        let message = try #require(sender.allSent.first?.message)
        index.add(InteractiveEvent(eventID: try EventID("$step"), sender: bob, timestamp: 600_000, envelope: try CardFixtures.envelope(of: message)), in: room)
        let before = model.revision
        await model.load()
        #expect(model.revision > before, "the rows read their step's progress again")
        #expect(model.waiting(.received) == 0)
        #expect(model.sections.map(\.group) == [.ready] && model.sections.first?.cards.count == 2)
    }

    @Test("waiting cards: the chat list's count follows the index and goes away with the account; reminders don't wait for the Cards page")
    func waitingCount() async throws {
        let index = FakeCardIndex(), reminders = FakeLocalReminders()
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        let model = WaitingCardsModel(pause: {})
        model.start(coordinator: coordinator(index: index), me: bob, changes: stream, reminders: reminders, now: { Date(timeIntervalSince1970: 1_000) })
        #expect(model.count == 0)
        try fill(index)
        continuation.yield()
        while model.count == 0 { await Task.yield() }
        #expect(model.count == 1, "the issued card; the accepted and the given one wait for nobody here")
        while reminders.latest(.card)?.isEmpty != false { await Task.yield() }
        #expect(reminders.latest(.card)?.map(\.identifier) == ["card-expiry:$accepted"])
        model.stop()
        #expect(model.count == 0)
        continuation.finish()
    }

    // MARK: Detail

    func detail(index: FakeCardIndex = FakeCardIndex(), sender: FakeInteractiveSendPort = FakeInteractiveSendPort(), as user: UserID? = nil,
                onChanged: (@MainActor () -> Void)? = nil) async throws -> CardDetailViewModel {
        let issued = try CardFixtures.root(id: "$card", at: 500_000)
        index.add(issued, in: room)
        let card = try #require(try await index.card(room: room, root: issued.eventID)?.card)
        return CardDetailViewModel(card: card, coordinator: coordinator(sender: sender, index: index), me: user ?? bob,
                                   name: { $0 == CardFixtures.alice ? "Alex" : "You" }, now: { clock }, onChanged: onChanged)
    }

    @Test("detail: the recipient accepts; the step goes into the card's room, mentioning the issuer, and stays 'sending' until the room has it")
    func detailPerform() async throws {
        let sender = FakeInteractiveSendPort(), index = FakeCardIndex()
        let changes = Mutex(0)
        let model = try await detail(index: index, sender: sender, onChanged: { changes.withLock { $0 += 1 } })
        #expect(model.plan.items == [.operation(.accept, .primary), .operation(.reject, .destructive)])
        await model.perform(.accept)
        let sent = try #require(sender.sent(in: room).first)
        #expect(sent.role == .notifyUpdate && sent.mentions == [alice] && sent.relatesTo == model.card.id)
        #expect(model.progress == .sending(.accept), "queued, not yet in the room")
        #expect(changes.withLock { $0 } == 1)
        // The room delivers the step: the index has it, the card moves on, nothing is pending.
        let message = try #require(sender.allSent.first?.message)
        index.add(InteractiveEvent(eventID: try EventID("$step"), sender: bob, timestamp: 600_000, envelope: try CardFixtures.envelope(of: message)), in: room)
        await model.reload()
        #expect(model.progress == .idle && model.card.state.phase == .accepted)
        #expect(model.plan.items == [.operation(.redeem, .primary), .viewInCollection])
    }

    @Test("detail: a failed step shows the error; Retry sends it again")
    func detailFailureAndRetry() async throws {
        let sender = FakeInteractiveSendPort()
        let model = try await detail(sender: sender)
        sender.failNextSend(with: .network(retryable: true))
        await model.perform(.accept)
        if case .failed(.accept, let message) = model.progress { #expect(!message.isEmpty) } else { Issue.record("expected failed") }
        #expect(sender.sent(in: room).isEmpty)
        await model.retry()
        #expect(sender.sent(in: room).count == 1 && model.progress == .sending(.accept))
    }

    @Test("detail: a step the card doesn't allow is refused and nothing is sent")
    func detailNotAllowed() async throws {
        let sender = FakeInteractiveSendPort()
        let model = try await detail(sender: sender)
        await model.perform(.redeem)
        if case .failed(.redeem, _) = model.progress {} else { Issue.record("expected failed") }
        #expect(sender.sent(in: room).isEmpty)
    }

    @Test("detail: the issuer sees only Withdraw on an issued card, and cannot accept")
    func detailIssuer() async throws {
        let model = try await detail(as: alice)
        #expect(model.plan.items == [.operation(.cancel, .destructive)])
    }
}
