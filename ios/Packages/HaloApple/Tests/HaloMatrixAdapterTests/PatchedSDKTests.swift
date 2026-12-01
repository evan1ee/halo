import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// What Halo's bindings patch to the SDK adds (D152, ADR-0027), against the throwaway server: V-SDKPATCH-1 (a timeline
/// shows a listed custom event type, and still folds edits and reactions into their target) and V-SDKPATCH-2 (a custom
/// event goes through the send queue, encrypted in an encrypted room, and survives the app being killed). Run with `infra/test/run.sh interop`.
extension InteropTests {
    static let updateType = "one.mbm.halo.interactive.update"

    @Test("A listed custom event type appears in the timeline; edits and reactions still don't (V-SDKPATCH-1)", .timeLimit(.minutes(3)))
    func customEventTypeInTimeline() async throws {
        let stage = try await TestStage()
        let (timeline, seen, handle) = try await Self.openRaw(stage.room, in: stage)
        defer { handle.cancel() }

        let root = try await stage.peer.send("Groceries", to: stage.room)
        let update = try await stage.peer.send(Self.update(root: root), type: Self.updateType, to: stage.room)
        let unlisted = try await stage.peer.send(["body": "not listed"], type: "one.mbm.halo.other", to: stage.room)
        let edit = try await stage.peer.send([
            "msgtype": "m.text", "body": "* Shopping", "m.new_content": ["msgtype": "m.text", "body": "Shopping"],
            "m.relates_to": ["rel_type": "m.replace", "event_id": root],
        ], to: stage.room)
        let reaction = try await stage.peer.send(
            ["m.relates_to": ["rel_type": "m.annotation", "event_id": root, "key": "👍"]], type: "m.reaction", to: stage.room)
        let last = try await stage.peer.send("last", to: stage.room)
        try await stage.wait(60, "the last message") { seen.remote(last) != nil }
        _ = timeline

        let shown = try #require(seen.remote(update), "the listed custom event isn't in the timeline")
        #expect(shown.isOther, "it is an `other` message-like item")
        #expect(shown.json?.contains("\"one.mbm.halo.interactive\"") == true, "its raw JSON holds the payload")
        #expect(shown.json?.contains("\"m.reference\"") == true, "and its relation")
        #expect(seen.remote(unlisted) == nil, "an unlisted custom type stays hidden")
        #expect(seen.remote(edit) == nil, "an edit stays folded into its target")
        #expect(seen.remote(reaction) == nil, "a reaction stays folded into its target")
        #expect(seen.remote(root) != nil)
    }

    @Test("A custom event is queued, echoed and delivered, also encrypted (V-SDKPATCH-2)", .timeLimit(.minutes(4)))
    func queuedRawSend() async throws {
        let stage = try await TestStage()
        let encrypted = try await stage.peer.makeEncryptedRoom()
        let joined = try await TestPeer(server: stage.direct, user: stage.user, password: stage.password)
        try await joined.join(encrypted)
        await joined.logout()
        let client = try await stage.session.signedInClient()

        for (room, isEncrypted) in [(stage.room, false), (encrypted, true)] {
            var opened: (Timeline, TimelineRecorder, TaskHandle)?
            for _ in 0..<60 where opened == nil {
                opened = try? await Self.openRaw(room, in: stage)  // best-effort: retried until the room has synced
                if opened == nil { try await Task.sleep(for: .milliseconds(500)) }
            }
            let (timeline, seen, handle) = try #require(opened)
            defer { handle.cancel() }
            let root = try await stage.peer.send("Groceries", to: room)
            try await stage.wait(60, "the root") { seen.remote(root) != nil }

            // Held in the queue while sending is off: a local echo, nothing on the server.
            await client.enableAllSendQueues(enable: false)
            let payload = try String(decoding: JSONSerialization.data(withJSONObject: Self.update(root: root)), as: UTF8.self)
            _ = try await timeline.sendRawQueued(eventType: Self.updateType, contentJson: payload)
            try await Task.sleep(for: .seconds(2))
            let echoes = seen.localEchoes()
            // Observed 2026-12-01: one `other` echo item, without raw JSON (local echoes carry none).
            #expect(echoes.count == 1 && echoes.allSatisfy(\.isOther), "the queued event shows as one local echo: \(echoes)")
            let onServerEarly = try await stage.peer.events(in: room).contains { Self.isUpdate($0, root: root, encrypted: isEncrypted) }
            #expect(!onServerEarly, "nothing leaves while the queue is off")

            await client.enableAllSendQueues(enable: true)
            try await stage.wait(60, "the update on the server") {
                try await stage.peer.events(in: room).contains { Self.isUpdate($0, root: root, encrypted: isEncrypted) }
            }
            try await stage.wait(60, "the update back in the timeline, readable") {
                seen.all().contains { $0.isRemote && $0.json?.contains("\"item.check\"") == true }
            }
        }
    }

    @Test("A queued custom event survives the app being killed and goes out once after the restart (V-SDKPATCH-2)", .timeLimit(.minutes(4)))
    func queuedRawSendSurvivesKill() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? "", direct = env["HALO_FAULT_DIRECT"] ?? ""
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-patch-kill-\(UUID().uuidString)")
        let peer = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await peer.logout() }
        let room = try await peer.makeEncryptedRoom()
        let joined = try await TestPeer(server: direct, user: user, password: password)
        try await joined.join(room)
        await joined.logout()
        let root = try await peer.send("Groceries", to: room)
        func delivered() async throws -> Int {
            try await peer.events(in: room).filter { Self.isUpdate($0, root: root, encrypted: true) }.count
        }

        // First run: the queue is stopped (as with no network), the update is queued, then the process "dies".
        let stored: StoredSession
        do {
            let session = MatrixSessionPort(baseDirectory: directory)
            let details = try await session.loginDetails(server: env["HALO_FAULT_SERVER"] ?? "")
            stored = try await session.loginPassword(PasswordCredentials(username: user, password: password, deviceDisplayName: "patch-kill"), on: details)
            let sync = SyncFollower(MatrixSyncPort(session: session))
            try await sync.start()
            var opened: (Timeline, TimelineRecorder, TaskHandle)?
            for _ in 0..<60 where opened == nil {
                opened = try? await Self.openRaw(room, on: session)  // best-effort: retried until the room has synced
                if opened == nil { try await Task.sleep(for: .milliseconds(500)) }
            }
            let (timeline, seen, handle) = try #require(opened)
            let client = try await session.signedInClient()
            await client.enableAllSendQueues(enable: false)
            let payload = try String(decoding: JSONSerialization.data(withJSONObject: Self.update(root: root)), as: UTF8.self)
            _ = try await timeline.sendRawQueued(eventType: Self.updateType, contentJson: payload)
            for _ in 0..<20 where seen.localEchoes().isEmpty { try await Task.sleep(for: .milliseconds(250)) }
            #expect(seen.localEchoes().count == 1, "queued before the kill")
            handle.cancel()
            await sync.stop()
        }
        try await Task.sleep(for: .seconds(2))
        #expect(try await delivered() == 0, "nothing went out before the kill")

        // Second run: the stored session comes back; nothing is sent again by hand.
        let session = MatrixSessionPort(baseDirectory: directory)
        Cleanup.current.add { try? await session.logout() }  // best-effort: test cleanup
        try await session.restore(stored)
        let sync = SyncFollower(MatrixSyncPort(session: session))
        Cleanup.current.add { await sync.stop() }
        try await sync.start()
        let deadline = ContinuousClock.now + .seconds(90)
        while try await delivered() == 0, ContinuousClock.now < deadline { try await Task.sleep(for: .seconds(1)) }
        try await Task.sleep(for: .seconds(6))  // a late duplicate would show up now
        #expect(try await delivered() == 1, "delivered once, encrypted, after the restart")
    }

    @Test("TimelineSession.sendInteractive: root and notify-update as m.text with the object, update as the silent type (ADR-0028)", .timeLimit(.minutes(3)))
    func sendInteractiveContract() async throws {
        let stage = try await TestStage()
        let hello = try await stage.peer.send("hello", to: stage.room)
        try await stage.wait(60, "the peer's message") { try await stage.peer.events(in: stage.room).contains { $0["event_id"] as? String == hello } }
        let peerID = try UserID(try #require(try await stage.peer.events(in: stage.room).first { $0["event_id"] as? String == hello }?["sender"] as? String))
        func content(where match: ([String: Any]) -> Bool) async throws -> [String: Any]? {
            try await stage.peer.events(in: stage.room).first(where: match)?["content"] as? [String: Any]
        }

        let list = ListModule.Root(title: "Groceries", mode: .checklist, items: [.init(id: "k3f9q2", text: "Milk")])
        try await stage.timeline.sendInteractive(try ListModule.outgoingRoot(list))
        var rootID: EventID?
        try await stage.wait(60, "the root on the server") {
            let event = try await stage.peer.events(in: stage.room).first { ($0["content"] as? [String: Any])?[InteractiveCodec.contentKey] != nil }
            rootID = (event?["event_id"] as? String).flatMap { try? EventID($0) }
            return rootID != nil
        }
        let root = try #require(rootID)
        let rootContent = try #require(try await content { $0["event_id"] as? String == root.rawValue })
        #expect(rootContent["msgtype"] as? String == "m.text")
        #expect(rootContent["body"] as? String == "☑️ Checklist: Groceries\n• Milk")
        #expect(rootContent["formatted_body"] == nil, "plain text, no Markdown")
        #expect((rootContent["m.mentions"] as? [String: Any])?.isEmpty == true)
        #expect(rootContent["m.relates_to"] == nil)

        struct Check: Encodable { let item: String; let checked: Bool }
        try await stage.timeline.sendInteractive(try ListModule.outgoingOperation(.check, data: Check(item: "k3f9q2", checked: true), root: root, opID: "op-1"))
        try await stage.wait(60, "the update on the server") {
            try await stage.peer.events(in: stage.room).contains { Self.isUpdate($0, root: root.rawValue, encrypted: false) }
        }

        let item = ListModule.reduce(list, creator: peerID, operations: []).items[0]
        try await stage.timeline.sendInteractive(try ListModule.outgoingAssignment(item: item, to: peerID, assigneeName: "Peer", root: root, opID: "op-2"))
        var notify: [String: Any]?
        try await stage.wait(60, "the notify-update on the server") {
            notify = try await content { ($0["content"] as? [String: Any])?["body"] as? String == "📌 assigned “Milk” to Peer" }
            return notify != nil
        }
        let assignment = try #require(notify)
        #expect((assignment["m.mentions"] as? [String: Any])?["user_ids"] as? [String] == [peerID.rawValue])
        #expect((assignment["m.relates_to"] as? [String: Any])?["rel_type"] as? String == "m.reference")
        #expect((assignment["m.relates_to"] as? [String: Any])?["event_id"] as? String == root.rawValue)
        #expect(InteractiveCodec.decode(type: "m.room.message", content: assignment)?.role == .notifyUpdate)
    }

    // MARK: Helpers

    static func update(root: String) -> [String: Any] {
        [
            "m.relates_to": ["rel_type": "m.reference", "event_id": root],
            "one.mbm.halo.interactive": [
                "kind": "organize.list", "v": 1, "op": "item.check", "op_id": UUID().uuidString.lowercased(),
                "data": ["item": "k3f9q2", "checked": true],
            ],
        ]
    }

    /// The update as the server stores it: its own type in a clear room; `m.room.encrypted` with the relation left in clear otherwise.
    static func isUpdate(_ event: [String: Any], root: String, encrypted: Bool) -> Bool {
        let content = event["content"] as? [String: Any] ?? [:]
        let relation = content["m.relates_to"] as? [String: Any] ?? [:]
        guard relation["rel_type"] as? String == "m.reference", relation["event_id"] as? String == root else { return false }
        return event["type"] as? String == (encrypted ? "m.room.encrypted" : updateType)
    }

    /// A raw SDK timeline listing the update type, and what it has shown so far.
    static func openRaw(_ id: RoomID, in stage: TestStage) async throws -> (Timeline, TimelineRecorder, TaskHandle) {
        try await openRaw(id, on: stage.session)
    }

    static func openRaw(_ id: RoomID, on session: MatrixSessionPort) async throws -> (Timeline, TimelineRecorder, TaskHandle) {
        let room = try await session.room(id)
        let timeline = try await room.timelineWithConfiguration(configuration: TimelineConfiguration(
            focus: .live(hideThreadedEvents: false),
            filter: .includeCustom(eventTypes: [updateType], msgtypes: [], allCustomMsgtypes: false),
            internalIdPrefix: "patch-test", dateDividerMode: .daily, trackReadReceipts: .disabled, reportUtds: false))
        let recorder = TimelineRecorder()
        let handle = await timeline.addListener(listener: recorder)
        _ = try? await timeline.paginateBackwards(numEvents: 20)  // best-effort: the live part is what the tests read
        return (timeline, recorder, handle)
    }
}

/// Everything a raw timeline has shown, by event or transaction ID (a test-only listener: its only state is a `Mutex`).
final class TimelineRecorder: TimelineListener {
    struct Seen: Sendable, CustomStringConvertible {
        let id: String
        let isRemote: Bool
        let isOther: Bool
        let json: String?
        var description: String { "\(isRemote ? "event" : "local") other=\(isOther) json=\(json != nil)" }
    }

    private let seen = Mutex<[String: Seen]>([:])

    func onUpdate(diff: [MatrixRustSDK.TimelineDiff]) {
        for change in diff {
            switch change {
            case .append(let items), .reset(let items): items.forEach(record)
            case .pushBack(let item), .pushFront(let item), .insert(_, let item), .set(_, let item): record(item)
            default: break
            }
        }
    }

    private func record(_ item: MatrixRustSDK.TimelineItem) {
        guard let event = item.asEvent() else { return }
        var isOther = false
        if case .msgLike(let content) = event.content, case .other = content.kind { isOther = true }
        let (id, isRemote): (String, Bool) = switch event.eventOrTransactionId {
        case .eventId(let id): (id, true)
        case .transactionId(let id): (id, false)
        }
        let one = Seen(id: id, isRemote: isRemote, isOther: isOther, json: event.lazyProvider.latestJson())
        seen.withLock { $0[id] = one }
    }

    func remote(_ id: String) -> Seen? { seen.withLock { $0[id] }.flatMap { $0.isRemote ? $0 : nil } }
    func all() -> [Seen] { seen.withLock { Array($0.values) } }
    func localEchoes() -> [Seen] { all().filter { !$0.isRemote } }
}
