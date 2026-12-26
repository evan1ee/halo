import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

@Suite("Scheduled Send coordinator")
@MainActor
struct ScheduledSendCoordinatorTests {
    private final class Clock: Sendable {
        private let time = Mutex(Date(timeIntervalSince1970: 1_800_000_000))
        var now: Date { time.withLock { $0 } }
        func advance(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
    }

    private final class App {
        var marked: [RoomID] = []
        var markError: HaloError?
    }

    private let clock = Clock(), store = FakeScheduledMessages(), server = FakeScheduledSendServer(), app = App()
    private let room: RoomID

    init() throws { room = try RoomID("!r:x.org") }

    /// Its own timer never fires here: the tests say when to check.
    private func coordinator() async -> ScheduledSendCoordinator {
        let clock = clock, app = app
        let coordinator = ScheduledSendCoordinator(now: { clock.now }, sleep: { _ in throw CancellationError() })
        await coordinator.attach(store: store, port: server, environment: .init(
            markUnread: { (room: RoomID) async throws(HaloError) in
                if let error = app.markError { throw error }
                app.marked.append(room)
            }))
        await coordinator.refresh()
        return coordinator
    }

    private var inAnHour: Date { clock.now.addingTimeInterval(3_600) }

    @Test("scheduled, sent at its time, and gone from the list once the chat has it")
    func sends() async throws {
        let coordinator = await coordinator()
        #expect(coordinator.isAvailable)
        let message = try await coordinator.schedule("Good morning", in: room, at: inAnHour)
        #expect(message.state == .scheduled && message.delayID == "d1" && store.rows == [message] && coordinator.messages(in: room) == [message])
        clock.advance(3_605)
        await coordinator.check()
        #expect(coordinator.messages == [message], "the server is late")
        server.send("d1")
        await coordinator.check()
        #expect(coordinator.messages.isEmpty && store.rows.isEmpty && app.marked.isEmpty)
    }

    @Test("what can't be scheduled is refused before the server is asked")
    func refusals() async throws {
        let coordinator = await coordinator()
        for (text, date) in [("  ", inAnHour), ("Hi", clock.now.addingTimeInterval(30)), ("Hi", clock.now.addingTimeInterval(31 * 86_400))] {
            await #expect(throws: HaloError.self) { try await coordinator.schedule(text, in: room, at: date) }
        }
        server.answer(.refuse(.forbidden))
        await #expect(throws: HaloError.forbidden) { try await coordinator.schedule("Hi", in: room, at: inAnHour) }
        store.fail(with: .storage(.unavailable))
        server.answer(.normal)
        await #expect(throws: HaloError.self) { try await coordinator.schedule("Hi", in: room, at: inAnHour) }
        #expect(server.scheduled.isEmpty && coordinator.messages.isEmpty && store.rows.isEmpty)
    }

    @Test("no more messages than the server allows")
    func count() async throws {
        server.setLimits(ScheduledSendLimits(maximumDelay: 86_400, maximumWaiting: 1))
        let coordinator = await coordinator()
        try await coordinator.schedule("1", in: room, at: inAnHour)
        await #expect(throws: HaloError.invalidInput("SCHEDULE_COUNT")) { try await coordinator.schedule("2", in: room, at: inAnHour) }
    }

    @Test("a server without delayed events offers nothing; one that can't be reached keeps what was known")
    func unsupported() async throws {
        let coordinator = await coordinator()
        server.setOffline(true)
        await coordinator.refresh()
        #expect(coordinator.isAvailable)
        server.setOffline(false)
        server.setLimits(nil)
        await coordinator.refresh()
        #expect(!coordinator.isAvailable)
    }

    @Test("the next launch offers it before the server answers, also offline, and drops it when the server stops offering it")
    func remembersLimits() async throws {
        await coordinator().detach()
        server.setOffline(true)
        let offline = await coordinator()
        #expect(offline.isAvailable)
        server.setOffline(false)
        server.setLimits(nil)
        await offline.refresh()
        #expect(!offline.isAvailable)
        server.setOffline(true)
        #expect(await !coordinator().isAvailable)
    }

    @Test("a lost answer never schedules twice: after a restart the server's list tells")
    func lostAnswer() async throws {
        server.answer(.lost)
        let first = await coordinator()
        #expect(try await first.schedule("Hi", in: room, at: inAnHour).state == .scheduling)
        first.detach()
        let second = await coordinator()
        #expect(second.messages.map(\.state) == [.scheduled] && second.messages.map(\.delayID) == ["d1"] && server.scheduled.count == 1)
    }

    @Test("a message that never reached the server is shown as not sent, not sent again")
    func neverArrived() async throws {
        server.answer(.unreached)
        let coordinator = await coordinator()
        try await coordinator.schedule("Hi", in: room, at: inAnHour)
        await coordinator.check()
        #expect(coordinator.messages.map(\.state) == [.scheduling])
        clock.advance(61)
        await coordinator.check()
        #expect(coordinator.messages.map(\.state) == [.notSent(.missing)] && server.scheduled.isEmpty)
        #expect(try await coordinator.cancel(coordinator.messages[0].id) == .cancelled)
        #expect(store.rows.isEmpty)
    }

    @Test("a message the server dropped says so; in a chat that can't be read Halo doesn't claim either")
    func dropped() async throws {
        let coordinator = await coordinator(), closed = try RoomID("!closed:x.org")
        try await coordinator.schedule("a", in: room, at: inAnHour)
        try await coordinator.schedule("b", in: closed, at: inAnHour.addingTimeInterval(1))
        server.setUnreadable(closed)
        clock.advance(3_602)
        server.lose("d1")
        server.lose("d2")
        await coordinator.check()
        #expect(coordinator.messages.map(\.state) == [.checking(since: clock.now), .checking(since: clock.now)])
        clock.advance(60)
        await coordinator.check()
        #expect(coordinator.messages.map(\.state) == [.notSent(.missing), .notSent(.unconfirmed)])
    }

    @Test("a chat that always fails doesn't keep the other messages from being checked")
    func oneBrokenChat() async throws {
        let coordinator = await coordinator(), broken = try RoomID("!broken:x.org")
        try await coordinator.schedule("a", in: broken, at: inAnHour)
        try await coordinator.schedule("b", in: broken, at: inAnHour.addingTimeInterval(1))
        try await coordinator.schedule("c", in: room, at: inAnHour.addingTimeInterval(2))
        server.setBroken(broken)
        for id in ["d1", "d2", "d3"] { server.send(id) }
        await coordinator.check()
        #expect(coordinator.messages.map(\.text).sorted() == ["a", "b"])
    }

    @Test("offline nothing changes, even long after its time")
    func offline() async throws {
        let coordinator = await coordinator()
        try await coordinator.schedule("Hi", in: room, at: inAnHour)
        server.setOffline(true)
        clock.advance(90_000)
        await coordinator.check()
        #expect(coordinator.messages.map(\.state) == [.scheduled])
    }

    @Test("cancelling: done, too late, or not possible offline, where it stays scheduled")
    func cancel() async throws {
        let coordinator = await coordinator()
        let first = try await coordinator.schedule("1", in: room, at: inAnHour)
        #expect(try await coordinator.cancel(first.id) == .cancelled)
        #expect(server.waitingIDs.isEmpty && store.rows.isEmpty)

        let second = try await coordinator.schedule("2", in: room, at: inAnHour)
        server.setOffline(true)
        await #expect(throws: HaloError.self) { try await coordinator.cancel(second.id) }
        #expect(coordinator.messages == [second] && store.rows == [second])
        server.setOffline(false)
        server.send("d2")
        #expect(try await coordinator.cancel(second.id) == .alreadySent)
        #expect(coordinator.messages.isEmpty)
    }

    @Test("cancelled at the very moment the server sends it: Halo doesn't say cancelled until the chat tells")
    func cancelRace() async throws {
        let coordinator = await coordinator()
        let message = try await coordinator.schedule("1", in: room, at: inAnHour)
        clock.advance(3_600)
        server.lose("d1")  // taken from the list, not in the chat yet
        #expect(try await coordinator.cancel(message.id) == .unclear)
        server.send("d1")
        await coordinator.check()
        #expect(coordinator.messages.isEmpty)
    }

    @Test("Halo ended while cancelling: the next launch finishes it")
    func cancelResumed() async throws {
        let id = UUID()
        try await store.save(ScheduledMessage(id: id, room: room, text: "Hi", isEncrypted: false, sendAt: inAnHour, requestedAt: clock.now, delayID: "d1", state: .cancelling))
        _ = await server.schedule(ScheduledMessage(room: room, text: "Hi", isEncrypted: false, sendAt: inAnHour, requestedAt: clock.now))
        let coordinator = await coordinator()
        #expect(coordinator.messages.isEmpty && server.waitingIDs.isEmpty && store.rows.isEmpty)
    }

    @Test("a chat that can't be marked for good doesn't keep the row")
    func markRefused() async throws {
        let coordinator = await coordinator()
        server.setUnread(room)
        try await coordinator.schedule("1", in: room, at: inAnHour)
        server.send("d1")
        app.markError = .forbidden
        await coordinator.check()
        #expect(coordinator.messages.isEmpty)
    }

    @Test("send now sends it and clears the row")
    func sendNow() async throws {
        let coordinator = await coordinator()
        let message = try await coordinator.schedule("1", in: room, at: inAnHour)
        try await coordinator.sendNow(message.id)
        #expect(server.sentIDs == ["d1"] && coordinator.messages.isEmpty)
    }

    @Test("unread messages before it stay unread, unless the chat is open; a mark that fails is tried again")
    func unread() async throws {
        let coordinator = await coordinator()
        server.setUnread(room)
        try await coordinator.schedule("1", in: room, at: inAnHour)
        server.send("d1")
        app.markError = .network(retryable: true)
        await coordinator.check()
        #expect(coordinator.messages.count == 1 && app.marked.isEmpty)
        app.markError = nil
        await coordinator.check()
        #expect(coordinator.messages.isEmpty && app.marked == [room])

        coordinator.setReading(room, true)
        try await coordinator.schedule("2", in: room, at: inAnHour)
        server.send("d2")
        await coordinator.check()
        #expect(coordinator.messages.isEmpty && app.marked == [room])
    }

    @Test("a chat that got encrypted: the readable message is cancelled and shown, an encrypted one stays")
    func becameEncrypted() async throws {
        let coordinator = await coordinator(), other = try RoomID("!other:x.org")
        server.setEncrypted(other)
        try await coordinator.schedule("clear", in: room, at: inAnHour)
        try await coordinator.schedule("secret", in: other, at: inAnHour.addingTimeInterval(1))
        server.setEncrypted(room)
        await coordinator.check()
        #expect(coordinator.messages.map(\.state) == [.notSent(.chatNowEncrypted), .scheduled] && server.waitingIDs == ["d2"])
    }

    @Test("signing out cancels everything and says how many the server sends all the same")
    func cancelAll() async throws {
        let coordinator = await coordinator()
        for text in ["1", "2", "3"] { try await coordinator.schedule(text, in: room, at: inAnHour) }
        server.setOffline(true)
        #expect(await coordinator.cancelAll() == 3)
        server.setOffline(false)
        #expect(await coordinator.cancelAll() == 0)
        #expect(server.waitingIDs.isEmpty && store.rows.isEmpty)
    }

    @Test("signing out cancels the others although one has no ID to cancel it by")
    func cancelAllWithUnclear() async throws {
        let coordinator = await coordinator()
        server.answer(.unreached)
        try await coordinator.schedule("unclear", in: room, at: inAnHour)
        server.answer(.normal)
        for delay in [1.0, 2] { try await coordinator.schedule("later", in: room, at: inAnHour.addingTimeInterval(delay)) }
        #expect(await coordinator.cancelAll() == 1)
        #expect(server.waitingIDs.isEmpty && store.rows.map(\.text) == ["unclear"])
    }

    @Test("a check that was already looking doesn't bring back a message that was dealt with meanwhile")
    func staleCheck() async throws {
        let coordinator = await coordinator()
        let message = try await coordinator.schedule("1", in: room, at: inAnHour)
        server.lose("d1")
        let server = server
        server.beforeNextProof {
            server.send("d1")
            _ = try? await coordinator.cancel(message.id)  // best-effort: the expectation below shows what it did
        }
        await coordinator.check()
        #expect(coordinator.messages.isEmpty && store.rows.isEmpty)
    }

    @Test("another account sees nothing of it")
    func detach() async throws {
        let coordinator = await coordinator()
        try await coordinator.schedule("1", in: room, at: inAnHour)
        coordinator.detach()
        #expect(coordinator.messages.isEmpty && !coordinator.isAvailable && store.rows.count == 1)
        await #expect(throws: HaloError.self) { try await coordinator.schedule("2", in: room, at: inAnHour) }
    }
}
