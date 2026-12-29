import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// The chat list's unsent status against a real server and send queue. Run with `infra/test/run.sh faults`.
extension FaultTests {
    @Test("Not sent survives a relaunch and a new incoming message; a retry in the chat clears it", .timeLimit(.minutes(4)))
    func notSentSurvivesRelaunch() async throws {
        let proxy = ProxyControl()
        try await proxy.heal()
        let (directory, peer, room) = try await Self.sharedRoom()
        let forbidden: [String: any Sendable] = ["errcode": "M_FORBIDDEN", "error": "no"]

        // First run: the server refuses the message for good.
        let stored: StoredSession
        do {
            let session = MatrixSessionPort(baseDirectory: directory)
            stored = try await Self.signIn(session)
            let sync = SyncFollower(MatrixSyncPort(session: session))
            try await sync.start()
            let list = UnsentListFollower(MatrixRoomListPort(session: session))
            let timeline = try await Self.open(room, on: session)
            try await proxy.fault(["action": "status", "status": 403, "body": forbidden, "path": "/send/"])
            try await timeline.send(text: "refused", mentions: [])
            try await list.wait("the row says not sent") { $0[room]?.preview?.sendState == .failed(recoverable: false) }
            #expect(list.rooms[room]?.preview?.text == "refused")
            await timeline.close()
            list.stop()
            await sync.stop()
        }
        try await peer.send("incoming", to: room)

        // Second run. The rows come from the store first, before any sync.
        let session = MatrixSessionPort(baseDirectory: directory)
        Cleanup.current.add {
            try? await proxy.heal()
            try? await session.logout()
        }
        try await session.restore(stored)
        let list = UnsentListFollower(MatrixRoomListPort(session: session))
        defer { list.stop() }
        try await list.wait("not sent before the first sync") { $0[room]?.preview?.sendState == .failed(recoverable: false) }
        let sync = SyncFollower(MatrixSyncPort(session: session))
        Cleanup.current.add { await sync.stop() }
        try await sync.start()
        try await list.wait("the incoming message arrived") { $0[room]?.latestEvent?.senderIsSelf == false }

        // Why the send queue is read at all: by itself the SDK has forgotten the failure now.
        guard case .remote = try await session.room(room).latestEvent() else { Issue.record("the SDK keeps the failure itself now: UnsentMessages may be simpler"); return }
        try await list.wait("still not sent") { $0[room]?.preview?.sendState == .failed(recoverable: false) }
        #expect(list.rooms[room]?.preview?.text == "refused")
        #expect((list.rooms[room]?.read.sdk.unreadMessages ?? 0) > 0, "the incoming message still counts as unread")

        try await proxy.heal()
        let timeline = try await Self.open(room, on: session)
        let mirror = TimelineMirror(timeline.items())
        let failed = try await mirror.wait(seconds: 30, "the failed message in the chat") { $0.own("refused")?.localID }
        try await timeline.retrySend(localID: failed)
        try await list.wait("sent after the retry") { $0[room]?.preview?.sendState == .sent }
        await timeline.close()
    }

    @Test("A message written after an offline launch shows as unsent, and as sent once the server is back", .timeLimit(.minutes(4)))
    func unsentAfterOfflineLaunch() async throws {
        let proxy = ProxyControl()
        try await proxy.heal()
        let (directory, peer, room) = try await Self.sharedRoom()
        try await peer.send("before", to: room)
        let stored: StoredSession
        do {
            let session = MatrixSessionPort(baseDirectory: directory)
            stored = try await Self.signIn(session)
            let sync = SyncFollower(MatrixSyncPort(session: session))
            try await sync.start()
            let list = UnsentListFollower(MatrixRoomListPort(session: session))
            try await list.wait("the room") { $0[room]?.preview?.text == "before" }
            list.stop()
            await sync.stop()
        }
        try await proxy.fault(["action": "refuse"])
        let session = MatrixSessionPort(baseDirectory: directory)
        Cleanup.current.add {
            try? await proxy.heal()
            try? await session.logout()
        }
        try await session.restore(stored)
        let list = UnsentListFollower(MatrixRoomListPort(session: session))
        defer { list.stop() }
        let sync = SyncFollower(MatrixSyncPort(session: session))
        Cleanup.current.add { await sync.stop() }
        try await sync.start()
        let timeline = try await Self.open(room, on: session)
        try await timeline.send(text: "written offline", mentions: [])
        try await list.wait("the row says unsent") { $0[room]?.preview?.sendState == .sending && $0[room]?.preview?.text == "written offline" }
        try await proxy.heal()
        try await list.wait("sent") { $0[room]?.preview?.sendState == .sent && $0[room]?.preview?.text == "written offline" }
        await timeline.close()
    }

    private static func sharedRoom() async throws -> (URL, TestPeer, RoomID) {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? "", direct = env["HALO_FAULT_DIRECT"] ?? ""
        let peer = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await peer.logout() }
        let room = try await peer.makeRoom()
        let joined = try await TestPeer(server: direct, user: user, password: password)
        try await joined.join(room)
        await joined.logout()
        return (FileManager.default.temporaryDirectory.appendingPathComponent("halo-unsent-\(UUID().uuidString)"), peer, room)
    }

    private static func signIn(_ session: MatrixSessionPort) async throws -> StoredSession {
        let details = try await session.loginDetails(server: env["HALO_FAULT_SERVER"] ?? "")
        return try await session.loginPassword(
            PasswordCredentials(username: env["HALO_FAULT_USER"] ?? "", password: env["HALO_FAULT_PASSWORD"] ?? "", deviceDisplayName: "unsent"), on: details)
    }

    private static func open(_ room: RoomID, on session: MatrixSessionPort) async throws -> any TimelineSession {
        for _ in 0..<60 {
            if let opened = try? await MatrixTimelinePort(session: session).open(room: room) { return opened }  // best-effort: retried until the room has synced
            try await Task.sleep(for: .milliseconds(500))
        }
        throw ContractViolation("the room didn't open")
    }
}

/// The room list as the app would hold it.
private final class UnsentListFollower: Sendable {
    private let list = Mutex<[RoomSummary]>([])
    private let task = Mutex<Task<Void, Never>?>(nil)

    init(_ port: MatrixRoomListPort) {
        let updates = port.updates(filter: .all)
        task.withLock {
            $0 = Task { [weak self] in
                for await update in updates {
                    let diffs: [RoomListDiff] = switch update {
                    case .diff(let diff): [diff]
                    case .diffs(let diffs): diffs
                    case .synced: []
                    }
                    self?.list.withLock { rooms in for diff in diffs { try? RoomListReducer.apply(diff, to: &rooms) } }
                }
                _ = port  // the subscription lives as long as this follows it
            }
        }
    }

    var rooms: [RoomID: RoomSummary] { list.withLock { Dictionary(uniqueKeysWithValues: $0.map { ($0.id, $0) }) } }
    func stop() { task.withLock { $0?.cancel() } }

    func wait(_ what: String, _ done: ([RoomID: RoomSummary]) -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(60)
        while !done(rooms) {
            guard ContinuousClock.now < deadline else { throw ContractViolation("\(what): not within 60 s; rows \(rooms.values.map { "\($0.preview?.text ?? "nil") \(String(describing: $0.preview?.sendState))" })") }
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}
