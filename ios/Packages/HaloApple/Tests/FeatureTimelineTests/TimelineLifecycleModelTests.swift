import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import FeatureTimeline

extension TimelineLifecycleModel {
    /// A joined room of which only the encryption matters.
    static func room(encrypted: Bool?) -> TimelineLifecycleModel {
        TimelineLifecycleModel(room: .init(banner: { nil }, isEncrypted: { encrypted }, leaveAndForget: {}, forget: {}, cancelJoinRequest: {}))
    }
}

@MainActor @Suite("TimelineLifecycleModel")
struct TimelineLifecycleModelTests {
    private nonisolated static let banned = RoomBannerState.banned(try! RoomID("!r:x.org"))

    private final class Room: Sendable {
        let calls = Mutex<[String]>([])
        let failure = Mutex<HaloError?>(nil)

        func act(_ name: String) throws(HaloError) {
            calls.withLock { $0.append(name) }
            if let error = failure.withLock({ $0 }) { throw error }
        }

        @MainActor var model: TimelineLifecycleModel {
            TimelineLifecycleModel(room: .init(
                banner: { TimelineLifecycleModelTests.banned }, isEncrypted: { true },
                leaveAndForget: { () async throws(HaloError) in try self.act("leave") },
                forget: { () async throws(HaloError) in try self.act("forget") },
                cancelJoinRequest: { () async throws(HaloError) in try self.act("cancel") }))
        }
    }

    @Test("a refresh shows the room's state and whether it is encrypted")
    func refresh() async {
        let model = Room().model
        #expect(model.banner == nil && model.isEncrypted == nil)
        #expect(await model.isEncryptedNow() == true, "asked for while unknown")
        await model.refresh()
        #expect(model.banner == Self.banned && model.isEncrypted == true)
        #expect(!model.hasClosedRoom)
    }

    @Test("each action does its own work and closes the room")
    func actions() async {
        let room = Room()
        let actions: [(String, @MainActor @Sendable (TimelineLifecycleModel) async -> Void)] = [
            ("leave", { await $0.leaveAndForget() }), ("forget", { await $0.forget() }), ("cancel", { await $0.cancelJoinRequest() }),
        ]
        for (name, action) in actions {
            let model = room.model
            await action(model)
            #expect(room.calls.withLock { $0.last } == name)
            #expect(model.hasClosedRoom && !model.isWorking && model.error == nil)
        }
    }

    @Test("a failure says why and keeps the room open; trying again clears it")
    func failure() async {
        let room = Room()
        let model = room.model
        room.failure.withLock { $0 = .network(retryable: true) }
        await model.forget()
        #expect(model.error != nil && !model.hasClosedRoom && !model.isWorking)
        room.failure.withLock { $0 = nil }
        await model.forget()
        #expect(model.error == nil && model.hasClosedRoom)
    }

    @Test("a second tap while the first is under way does nothing")
    func doubleTap() async {
        let (gate, open) = AsyncStream<Void>.makeStream()
        let started = Mutex(0)
        let model = TimelineLifecycleModel(room: .init(
            banner: { TimelineLifecycleModelTests.banned }, isEncrypted: { nil }, leaveAndForget: {},
            forget: { () async throws(HaloError) in
                started.withLock { $0 += 1 }
                for await _ in gate { break }
            },
            cancelJoinRequest: {}))
        let first = Task { await model.forget() }
        while started.withLock({ $0 }) == 0 { await Task.yield() }
        await model.forget()
        #expect(started.withLock { $0 } == 1 && model.isWorking)
        open.yield()
        await first.value
        #expect(model.hasClosedRoom)
    }

    @Test("without a room nothing is shown and nothing happens")
    func unwired() async {
        let model = TimelineLifecycleModel()
        await model.refresh()
        await model.leaveAndForget()
        #expect(model.banner == nil && model.isEncrypted == nil && !model.hasClosedRoom)
    }
}
