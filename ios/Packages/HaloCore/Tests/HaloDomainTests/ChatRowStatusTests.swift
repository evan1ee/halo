import HaloDomain
import Testing

@Suite("ChatRowStatus: one status per chat, most urgent first")
struct ChatRowStatusTests {
    private func status(_ sendState: SendState, draft: String? = nil, hasUnread: Bool = false, isOffline: Bool = false) -> ChatRowStatus? {
        ChatRowStatus.of(sendState: sendState, draft: draft, hasUnread: hasUnread, isOffline: isOffline)
    }

    @Test("a permanent failure comes before everything, read or unread, online or offline")
    func notSentFirst() {
        for hasUnread in [false, true] {
            for isOffline in [false, true] {
                #expect(status(.failed(recoverable: false), draft: "typed", hasUnread: hasUnread, isOffline: isOffline) == .notSent)
            }
        }
    }

    @Test("a draft comes before a message on its way, and never in a chat with something unread")
    func draft() {
        #expect(status(.sent, draft: "typed") == .draft("typed"))
        #expect(status(.sending, draft: "typed") == .draft("typed"))
        #expect(status(.sent, draft: "typed", hasUnread: true) == nil)
        #expect(status(.sending, draft: "typed", hasUnread: true) == .sending)
        #expect(status(.sent, draft: " \n ") == nil)
    }

    @Test("a queued message waits while offline and is being sent otherwise; a failure that retries by itself counts as queued")
    func onItsWay() {
        for state in [SendState.sending, .failed(recoverable: true)] {
            #expect(status(state) == .sending)
            #expect(status(state, isOffline: true) == .waitingToSend)
        }
    }

    @Test("a confirmed message has no status, offline too")
    func confirmed() {
        #expect(status(.sent) == nil)
        #expect(status(.sent, isOffline: true) == nil)
    }
}
