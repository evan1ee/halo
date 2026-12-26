import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing

@MainActor @Suite("RoomDashboardModel")
struct RoomDashboardModelTests {
    // swiftlint:disable force_try
    private let room = try! RoomID("!r:x.org")
    private let elsewhere = try! RoomID("!other:x.org")
    private let me = try! UserID("@me:x.org")
    private let admin = try! UserID("@admin:x.org")
    // swiftlint:enable force_try

    private final class Stage: Sendable {
        let index = FakeCardIndex()
        let repairer = FakeCardIndexRepair()
        let polls: FakeRoomPollSession
        let isOpen = Mutex(true)
        let pollsError = Mutex<HaloError?>(nil)
        let badges = Mutex<Result<HaloBadgeGrants?, HaloError>>(.success(nil))
        let indexChanges = AsyncStream.makeStream(of: Void.self)
        let roomChanges = AsyncStream.makeStream(of: Void.self)

        init(polls: FakeRoomPollSession = FakeRoomPollSession([])) { self.polls = polls }

        var sources: RoomDashboardSources {
            RoomDashboardSources(
                index: { self.isOpen.withLock { $0 } ? self.index : nil }, repairer: repairer,
                openPolls: { () throws(HaloError) in
                    if let error = self.pollsError.withLock({ $0 }) { throw error }
                    return self.polls
                },
                badges: {
                    guard self.isOpen.withLock({ $0 }) else { return nil }
                    return { () throws(HaloError) in try self.badges.withLock { $0 }.get() }
                },
                indexChanges: { self.indexChanges.stream }, roomChanges: { self.roomChanges.stream })
        }
    }

    private func model(_ stage: Stage) -> RoomDashboardModel {
        RoomDashboardModel(room: room, me: me, sources: stage.sources, pause: { await Task.yield() }, now: { Date(timeIntervalSince1970: 1_000) })
    }

    @Test("The pill and the tab share one dashboard while either shows it; another account gets its own")
    func shared() throws {
        let dashboards = RoomDashboards(), stage = Stage()
        var made = 0
        func open(as user: UserID) -> RoomDashboardModel {
            dashboards.model(for: room, me: user) {
                made += 1
                return RoomDashboardModel(room: room, me: user, sources: stage.sources)
            }
        }
        var pill: RoomDashboardModel? = open(as: me)
        #expect(open(as: me) === pill)
        #expect(made == 1)
        #expect(open(as: admin).me == admin)
        pill = open(as: me)
        #expect(made == 3)
        pill = nil
        _ = open(as: me)
        #expect(made == 4, "Nothing showed it any more")
        #expect(pill == nil)
    }

    private func addList(_ id: String, to stage: Stage, in room: RoomID) throws {
        let message = try ListModule.outgoingRoot(.init(title: id, mode: .todo, items: [.init(id: "aaaaaa", text: "Tickets")]))
        let content: [String: Any] = [InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: message.payload), "msgtype": "m.text", "body": message.body]
        let envelope = try #require(InteractiveCodec.decode(type: "m.room.message", content: content))
        stage.index.add(InteractiveEvent(eventID: try EventID("$" + id), sender: me, timestamp: 1, envelope: envelope), in: room)
    }

    private func poll(_ id: String, ended: Bool = false) throws -> RoomPoll {
        RoomPoll(id: try EventID("$" + id), senderName: nil, timestamp: Date(timeIntervalSince1970: 1), details: PollDetails(
            question: id, options: [PollOption(text: "A"), PollOption(text: "B")], ended: ended))
    }

    private func settle(until done: () -> Bool) async {
        for _ in 0..<2_000 where !done() { await Task.yield() }
        #expect(done())
    }

    @Test("reads only this chat and follows each source")
    func follows() async throws {
        let stage = Stage(polls: FakeRoomPollSession([try poll("lunch")]))
        try addList("trip", to: stage, in: room)
        try addList("other", to: stage, in: elsewhere)
        let model = model(stage)
        #expect(model.itemsStatus == .loading && model.pollsStatus == .loading && model.badgesStatus == .loading, "nothing is claimed before it was read")
        model.start()
        model.start()
        await settle { model.itemsStatus == .loaded && model.pollsStatus == .loaded && model.badgesStatus == .loaded }
        #expect(model.dashboard.lists.map(\.title) == ["trip"])
        #expect(model.dashboard.highlights == [.init(kind: .todos, count: 1), .init(kind: .polls, count: 1)])

        stage.polls.set([try poll("lunch", ended: true)])
        await settle { model.dashboard.polls.isEmpty }
        stage.index.remove(try EventID("$trip"), in: room)
        stage.indexChanges.continuation.yield()
        await settle { model.dashboard.isEmpty }
    }

    @Test("the account opens a moment after the chat: loading until then, neither empty nor locked")
    func lateIndex() async throws {
        let stage = Stage()
        try addList("trip", to: stage, in: room)
        stage.isOpen.withLock { $0 = false }
        let model = model(stage)
        model.start()
        await settle { model.pollsStatus == .loaded }
        #expect(model.itemsStatus == .loading && model.badgesStatus == .loading)
        stage.isOpen.withLock { $0 = true }
        await settle { model.itemsStatus == .loaded && model.badgesStatus == .loaded && model.dashboard.lists.count == 1 }
    }

    @Test("one source that fails says so, keeps what it had and leaves the others alone; refresh asks again")
    func failures() async throws {
        let stage = Stage()
        try addList("trip", to: stage, in: room)
        stage.pollsError.withLock { $0 = .network(retryable: true) }
        let model = model(stage)
        model.start()
        await settle { model.itemsStatus == .loaded && model.pollsStatus == .failed(.network(retryable: true)) }

        stage.index.fail(with: .storage(.unavailable))
        stage.badges.withLock { $0 = .failure(.network(retryable: true)) }
        await model.refresh()
        #expect(model.itemsStatus == .locked && model.badgesStatus == .failed(.network(retryable: true)))
        #expect(model.dashboard.lists.count == 1)

        stage.index.fail(with: nil)
        stage.badges.withLock { $0 = .success(nil) }
        stage.pollsError.withLock { $0 = nil }
        stage.polls.set([try poll("lunch")])
        await model.refresh()
        await settle { model.pollsStatus == .loaded && model.dashboard.polls.count == 1 }
        #expect(model.itemsStatus == .loaded && model.badgesStatus == .loaded)
    }

    @Test("opening the tab looks further back for polls once, and asks the server for missed steps")
    func open() async throws {
        let stage = Stage(polls: FakeRoomPollSession([], older: [try poll("old")]))
        try addList("trip", to: stage, in: room)
        let model = model(stage)
        #expect(model.hasOlderPolls)
        await model.open()
        #expect(model.dashboard.polls.map(\.details.question) == ["old"] && !model.hasOlderPolls && !model.isLookingForPolls)
        #expect(stage.repairer.requests.map { $0.map(\.root.rawValue) } == [["$trip"]])
    }

    @Test("an award waiting for me counts; a badge someone holds is shown but isn't open")
    func badges() async throws {
        let server = FakeHaloBadgeServer(), ids = Mutex(0)
        server.join(admin, room, powerLevel: 100)
        server.join(me, room)
        func service(_ user: UserID) -> HaloBadgeService {
            HaloBadgeService(transport: FakeHaloBadgeTransport(server: server, user: user), outbox: FakeHaloBadgeOutbox(), identities: FakeIdentityChanges(),
                             now: { 5_000 }, newID: { ids.withLock { $0 += 1; return "generated_id_\($0)" } })
        }
        let artwork = HaloBadgeArtwork.template(HaloBadgeTemplate(shape: .shield, material: .silver, symbol: "star.fill"))
        let badge = try await service(admin).createBadge(name: "Helper", description: "", artwork: artwork, in: room)
        _ = try await service(admin).award(badge, to: [me], message: nil, in: room)
        func grants() async throws -> HaloBadgeGrants {
            let snapshot = try await service(me).snapshot(of: room)
            return HaloBadgeGrants(visible: snapshot.visibleGrants, members: snapshot.members)
        }

        let stage = Stage()
        let offered = try await grants()
        stage.badges.withLock { $0 = .success(offered) }
        let model = model(stage)
        model.start()
        await settle { model.dashboard.badges.waiting.count == 1 }
        #expect(model.dashboard.highlights == [.init(kind: .badges, count: 1)] && model.dashboard.needsMe)

        let award = try #require(offered.visible.first)
        try await service(me).respond(.accept, to: award)
        let accepted = try await grants()
        stage.badges.withLock { $0 = .success(accepted) }
        stage.roomChanges.continuation.yield()
        await settle { model.dashboard.badges.waiting.isEmpty }
        #expect(model.dashboard.badges.held == 1 && model.dashboard.badges.heldByMe == 1 && model.dashboard.highlights.isEmpty && !model.dashboard.isEmpty)
    }

    @Test("when the chat closes, the polls close with it")
    func closes() async throws {
        let stage = Stage()
        var model: RoomDashboardModel? = model(stage)
        weak let gone = model
        model?.start()
        await settle { model?.pollsStatus == .loaded && model?.itemsStatus == .loaded && model?.badgesStatus == .loaded }
        model = nil
        await settle { gone == nil && stage.polls.isClosed }
    }
}
