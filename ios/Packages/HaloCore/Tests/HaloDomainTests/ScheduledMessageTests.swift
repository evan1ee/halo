import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("Scheduled messages")
struct ScheduledMessageTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func message(in delay: TimeInterval = 3_600, id: String? = "d1", _ state: ScheduledMessage.State = .scheduled) throws -> ScheduledMessage {
        ScheduledMessage(room: try RoomID("!r:x.org"), text: "Good morning", isEncrypted: true, sendAt: now.addingTimeInterval(delay),
                         requestedAt: now, delayID: id, state: state)
    }

    private func waiting(_ message: ScheduledMessage, id: String = "d1") -> WaitingDelayedEvent {
        WaitingDelayedEvent(delayID: id, room: message.room, delayMilliseconds: message.delayMilliseconds)
    }

    @Test("while the server lists it nothing changes, also after its time (a server that is late)")
    func stillWaiting() throws {
        let message = try message()
        for time in [now, now.addingTimeInterval(9_000)] {
            #expect(ScheduledMessagePolicy.compare(message, with: [waiting(message)], known: [], now: time) == .unchanged)
        }
    }

    @Test("an answer that got lost: the message is recognised by chat and exact delay, never by another message's entry")
    func adopts() throws {
        let lost = try message(id: nil, .scheduling)
        var found = lost
        found.delayID = "d9"
        found.state = .scheduled
        #expect(ScheduledMessagePolicy.compare(lost, with: [waiting(lost, id: "d9")], known: [], now: now) == .update(found))
        #expect(ScheduledMessagePolicy.compare(lost, with: [waiting(lost, id: "d9")], known: ["d9"], now: now) == .lookUp(lost))
        let other = WaitingDelayedEvent(delayID: "d9", room: lost.room, delayMilliseconds: lost.delayMilliseconds + 1)
        #expect(ScheduledMessagePolicy.compare(lost, with: [other], known: [], now: now) == .lookUp(lost))
    }

    @Test("gone from the list is never taken for sent: only the message in the chat is")
    func goneNeedsProof() throws {
        let gone = try message()
        var checking = gone
        checking.state = .checking(since: now)
        #expect(ScheduledMessagePolicy.compare(gone, with: [], known: [], now: now) == .lookUp(checking))
        #expect(ScheduledMessagePolicy.conclude(checking, .sent, now: now) == nil)
        #expect(ScheduledMessagePolicy.conclude(checking, .absent, now: now.addingTimeInterval(59)) == checking, "it may still turn up")
        #expect(ScheduledMessagePolicy.conclude(checking, .absent, now: now.addingTimeInterval(60))?.state == .notSent(.missing))
        #expect(ScheduledMessagePolicy.conclude(checking, .unreadable, now: now.addingTimeInterval(60))?.state == .notSent(.unconfirmed))
    }

    @Test("found missing long after its time, the answer is final at once")
    func longOverdue() throws {
        let late = now.addingTimeInterval(90_000)
        let checking = try message(.checking(since: late))
        #expect(ScheduledMessagePolicy.conclude(checking, .absent, now: late)?.state == .notSent(.missing))
    }

    @Test("a cancelled message that is gone leaves without a complaint")
    func cancelled() throws {
        let cancelling = try message(.cancelling)
        #expect(ScheduledMessagePolicy.compare(cancelling, with: [], known: [], now: now) == .lookUp(cancelling))
        #expect(ScheduledMessagePolicy.conclude(cancelling, .absent, now: now.addingTimeInterval(61)) == nil)
    }

    @Test("not sent stays not sent, whatever the server lists")
    func notSentStays() throws {
        let failed = try message(.notSent(.missing))
        #expect(ScheduledMessagePolicy.compare(failed, with: [waiting(failed)], known: [], now: now) == .unchanged)
        #expect(ScheduledMessagePolicy.conclude(failed, .absent, now: now.addingTimeInterval(9_000)) == failed)
        #expect(ScheduledMessagePolicy.nextCheck([failed], now: now) == nil)
    }

    @Test("the next check is shortly after the soonest message's time, and soon while something is open")
    func nextCheck() throws {
        let soon = try message(in: 120), later = try message(in: 7_200), open = try message(.checking(since: now))
        #expect(ScheduledMessagePolicy.nextCheck([later, soon], now: now) == now.addingTimeInterval(125))
        #expect(ScheduledMessagePolicy.nextCheck([soon], now: now.addingTimeInterval(500)) == now.addingTimeInterval(530), "a late server isn't asked all the time")
        #expect(ScheduledMessagePolicy.nextCheck([later, open], now: now) == now.addingTimeInterval(15))
    }

    @Test("a server that allows no delay or no messages offers nothing; dates outside the limits aren't allowed")
    func limits() throws {
        #expect(ScheduledSendLimits(maximumDelay: 0, maximumWaiting: 100) == nil)
        #expect(ScheduledSendLimits(maximumDelay: 86_400, maximumWaiting: 0) == nil)
        let limits = try #require(ScheduledSendLimits(maximumDelay: 86_400, maximumWaiting: 100))
        #expect(limits.allows(now.addingTimeInterval(60), now: now) && limits.allows(now.addingTimeInterval(86_400), now: now))
        #expect(!limits.allows(now.addingTimeInterval(59), now: now) && !limits.allows(now.addingTimeInterval(86_401), now: now))
    }

    @Test("plain text has no formatted body; mentions, replies and formatting are what a message sent now carries")
    func content() throws {
        func object(_ message: ScheduledMessage) throws -> [String: Any] {
            try #require(try JSONSerialization.jsonObject(with: Data(try ScheduledMessageContent.json(message).utf8)) as? [String: Any])
        }
        let plain = try object(try message())
        #expect(plain["msgtype"] as? String == "m.text" && plain["body"] as? String == "Good morning")
        #expect(plain["formatted_body"] == nil && (plain["m.mentions"] as? [String: Any])?.isEmpty == true && plain["m.relates_to"] == nil)

        let bob = try UserID("@bob:x.org"), ann = try UserID("@ann:x.org")
        let rich = try object(ScheduledMessage(
            room: try RoomID("!r:x.org"), text: "Hi @Bob <3", mentions: [Mention(user: bob, name: "Bob")], replyTo: try EventID("$e"), replyToSender: ann,
            isEncrypted: false, sendAt: now, requestedAt: now))
        #expect(rich["body"] as? String == "Hi @Bob <3")
        let html = try #require(rich["formatted_body"] as? String)
        #expect(html.contains("https://matrix.to/#/") && html.contains("&lt;3"))
        #expect((rich["m.mentions"] as? [String: Any])?["user_ids"] as? [String] == [bob.rawValue, ann.rawValue])
        #expect(((rich["m.relates_to"] as? [String: Any])?["m.in_reply_to"] as? [String: Any])?["event_id"] as? String == "$e")
    }
}
