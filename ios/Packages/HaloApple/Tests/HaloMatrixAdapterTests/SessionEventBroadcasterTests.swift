import HaloDomain
import Testing

@testable import HaloMatrixAdapter

@Suite("SessionEventBroadcaster (F-06)", .timeLimit(.minutes(1)))
struct SessionEventBroadcasterTests {
    private func drain(_ stream: AsyncStream<SessionEvent>) async -> [SessionEvent] {
        var events: [SessionEvent] = []
        for await event in stream { events.append(event) }
        return events
    }

    @Test("an event emitted right after subscribing is delivered")
    func emitImmediatelyAfterSubscribe() async {
        let broadcaster = SessionEventBroadcaster()
        let updates = broadcaster.subscribe()
        broadcaster.emit(.loggedOut)
        broadcaster.finish()
        #expect(await drain(updates) == [.loggedOut])
    }

    @Test("every subscriber gets every event, in order")
    func fanOut() async {
        let broadcaster = SessionEventBroadcaster()
        let first = broadcaster.subscribe()
        let second = broadcaster.subscribe()
        broadcaster.emit(.softLoggedOut)
        broadcaster.emit(.loggedOut)
        broadcaster.finish()
        #expect(await drain(first) == [.softLoggedOut, .loggedOut])
        #expect(await drain(second) == [.softLoggedOut, .loggedOut])
    }
}
