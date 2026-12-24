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
        // Held in the queue, so the local echo can be looked at: it has no JSON, and must still be known as an update.
        let client = try await stage.session.signedInClient()
        await client.enableAllSendQueues(enable: false)
        try await stage.timeline.sendInteractive(try ListModule.outgoingOperation(.check, data: Check(item: "k3f9q2", checked: true), root: root, opID: "op-1"))
        try await stage.wait(60, "the tick's local echo") { !stage.mirror.pendingEvents().isEmpty }
        let echo = try #require(stage.mirror.pendingEvents().first)
        #expect(echo.eventType == Self.updateType && echo.isInteractiveUpdate, "a pending update has no row: \(echo)")
        await client.enableAllSendQueues(enable: true)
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

    @Test("Roots keep their object after a restart: own and peer, clear and encrypted (IMV-1, ADR-0028)", .timeLimit(.minutes(5)))
    func interactiveRootsAfterRestart() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-imv1-\(UUID().uuidString)")
        Cleanup.current.add { try? FileManager.default.removeItem(at: directory) }  // best-effort: test cleanup
        let peer = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await peer.logout() }
        let clear = try await peer.makeRoom(), encrypted = try await peer.makeEncryptedRoom()
        let joined = try await TestPeer(server: direct, user: user, password: password)
        try await joined.join(clear)
        try await joined.join(encrypted)
        await joined.logout()
        let tag = UUID().uuidString.prefix(8)
        func texts(_ mirror: TimelineMirror) -> Set<String> {
            Set(mirror.interactiveEvents().compactMap { $0.interactive.flatMap(EffectModule.decode)?.text })
        }
        func signIn(_ name: String, as account: String, into folder: URL) async throws -> (MatrixSessionPort, StoredSession, SyncFollower) {
            let session = MatrixSessionPort(baseDirectory: folder)
            let details = try await session.loginDetails(server: server)
            let stored = try await session.loginPassword(PasswordCredentials(username: account, password: password, deviceDisplayName: name), on: details)
            let sync = SyncFollower(MatrixSyncPort(session: session))
            try await sync.start()
            return (session, stored, sync)
        }
        func open(_ room: RoomID, on session: MatrixSessionPort) async throws -> (any TimelineSession, TimelineMirror) {
            var opened: (any TimelineSession)?
            for _ in 0..<60 where opened == nil {
                opened = try? await MatrixTimelinePort(session: session).open(room: room)  // best-effort: retried until the room has synced
                if opened == nil { try await Task.sleep(for: .milliseconds(500)) }
            }
            let timeline = try #require(opened)
            return (timeline, TimelineMirror(timeline.items()))
        }

        // The peer's encrypted root comes from an SDK client of its own (plain HTTP can't encrypt); its clear root over HTTP.
        let (peerSession, _, peerSync) = try await signIn("imv1-peer", as: user + "peer",
                                                          into: FileManager.default.temporaryDirectory.appendingPathComponent("halo-imv1-peer-\(UUID().uuidString)"))
        Cleanup.current.add {
            await peerSync.stop()
            try? await peerSession.logout()  // best-effort: test cleanup
        }
        let peerOutgoing = try EffectModule.outgoing(.heartExplosion, text: "peer-clear-\(tag)")
        try await peer.send(["msgtype": "m.text", "body": peerOutgoing.body, InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: peerOutgoing.payload)], to: clear)

        let expectedClear: Set = ["own-clear-\(tag)", "peer-clear-\(tag)"], expectedEncrypted: Set = ["own-enc-\(tag)", "peer-enc-\(tag)"]
        let stored: StoredSession
        do {
            let (session, signedIn, sync) = try await signIn("imv1", as: user, into: directory)
            stored = signedIn
            let (clearTimeline, clearMirror) = try await open(clear, on: session)
            let (encryptedTimeline, encryptedMirror) = try await open(encrypted, on: session)
            let (peerTimeline, _) = try await open(encrypted, on: peerSession)
            try await clearTimeline.sendInteractive(try EffectModule.outgoing(.celebrationBurst, text: "own-clear-\(tag)"))
            try await encryptedTimeline.sendInteractive(try EffectModule.outgoing(.celebrationBurst, text: "own-enc-\(tag)"))
            try await peerTimeline.sendInteractive(try EffectModule.outgoing(.heartExplosion, text: "peer-enc-\(tag)"))
            _ = try await clearMirror.wait(seconds: 60, "clear roots before the restart") { texts($0).isSuperset(of: expectedClear) ? true : nil }
            _ = try await encryptedMirror.wait(seconds: 90, "encrypted roots before the restart") { texts($0).isSuperset(of: expectedEncrypted) ? true : nil }
            await peerTimeline.close()
            await clearTimeline.close()
            await encryptedTimeline.close()
            await sync.stop()
        }

        // A fresh launch on the same store: the objects are read again from the stored (decrypted) events, not the cache.
        InteractiveEventExtractor.clearCache()
        let restarted = MatrixSessionPort(baseDirectory: directory)
        Cleanup.current.add { try? await restarted.logout() }  // best-effort: test cleanup
        try await restarted.restore(stored)
        let sync = SyncFollower(MatrixSyncPort(session: restarted))
        Cleanup.current.add { await sync.stop() }
        try await sync.start()
        let (clearAgain, clearMirror) = try await open(clear, on: restarted)
        let (encryptedAgain, encryptedMirror) = try await open(encrypted, on: restarted)
        Cleanup.current.add {
            await clearAgain.close()
            await encryptedAgain.close()
        }
        _ = try await clearMirror.wait(seconds: 60, "clear roots after the restart") { texts($0).isSuperset(of: expectedClear) ? true : nil }
        _ = try await encryptedMirror.wait(seconds: 60, "encrypted roots after the restart") { texts($0).isSuperset(of: expectedEncrypted) ? true : nil }
        for event in clearMirror.interactiveEvents() + encryptedMirror.interactiveEvents() {
            #expect(event.interactive?.role == .root && event.interactive?.kind == .effect)
        }
    }

    @Test("Updates and notify-updates keep their reference: /relations lists both, the notify-update is one row (IMV-2)", .timeLimit(.minutes(4)))
    func interactiveRelations() async throws {
        let stage = try await TestStage()
        let encrypted = try await stage.peer.makeEncryptedRoom()
        let joined = try await TestPeer(server: stage.direct, user: stage.user, password: stage.password)
        try await joined.join(encrypted)
        await joined.logout()
        let me = try UserID(try await stage.session.signedInClient().userId())
        let peerID = try UserID(try #require(try await stage.peer.events(in: stage.room).first { $0["type"] as? String == "m.room.create" }?["sender"] as? String))

        for (room, isEncrypted) in [(stage.room, false), (encrypted, true)] {
            var opened: (any TimelineSession)?
            for _ in 0..<60 where opened == nil {
                opened = try? await MatrixTimelinePort(session: stage.session).open(room: room)  // best-effort: retried until the room has synced
                if opened == nil { try await Task.sleep(for: .milliseconds(500)) }
            }
            let timeline = try #require(opened)
            defer { Task { await timeline.close() } }
            let mirror = TimelineMirror(timeline.items())
            let title = "Venue \(UUID().uuidString.prefix(6))"
            let list = ListModule.Root(title: title, mode: .todo, items: [.init(id: "aaaaaa", text: "Book")])
            try await timeline.sendInteractive(try ListModule.outgoingRoot(list))
            let root = try await mirror.wait(seconds: 60, "the own root, confirmed") { mirror in
                mirror.interactiveEvents().first { $0.isOwn && $0.interactive.flatMap(ListModule.decodeRoot)?.title == title }?.eventID
            }

            struct Check: Encodable { let item: String; let checked: Bool }
            try await timeline.sendInteractive(try ListModule.outgoingOperation(.check, data: Check(item: "aaaaaa", checked: true), root: root, opID: "c-\(title)"))
            let item = ListModule.reduce(list, creator: me, operations: []).items[0]
            let notify = try ListModule.outgoingAssignment(item: item, to: peerID, assigneeName: "Peer", root: root, opID: "a-\(title)")
            try await timeline.sendInteractive(notify)

            var related: [String] = []
            try await stage.wait(60, "both in /relations (encrypted: \(isEncrypted))") {
                related = try await stage.peer.relations(of: root.rawValue, "m.reference", in: room)
                return related.count >= 2
            }
            #expect(related.count == 2, "the update and the notify-update, nothing else")
            let readBack = try await mirror.wait(seconds: 60, "both read back with their object") { mirror -> [InteractiveRole]? in
                let roles = mirror.interactiveEvents().filter { $0.interactive?.relatesTo == root }.compactMap { $0.interactive?.role }
                return roles.count >= 2 ? roles : nil
            }
            #expect(Set(readBack) == [.update, .notifyUpdate])
            try await Task.sleep(for: .seconds(3))  // a duplicate row from the echo would show up now
            #expect(mirror.rows(showing: notify.body) == 1, "the notify-update's echo and remote copy are one row")
        }
    }

    @Test("Interactive events another client sent inside a thread don't break the thread or the room (IMV-8)", .timeLimit(.minutes(3)))
    func interactiveInThread() async throws {
        let stage = try await TestStage()
        let tag = UUID().uuidString.prefix(6)
        let topic = try await stage.peer.send("Topic \(tag)", to: stage.room)
        func inThread(_ content: [String: Any]) -> [String: Any] {
            content.merging(["m.relates_to": ["rel_type": "m.thread", "event_id": topic, "is_falling_back": true,
                                              "m.in_reply_to": ["event_id": topic]]]) { $1 }
        }
        try await stage.peer.send(inThread(["msgtype": "m.text", "body": "before \(tag)"]), to: stage.room)
        let effect = try EffectModule.outgoing(.fireworkBurst, text: "thread-\(tag)")
        let object = try JSONSerialization.jsonObject(with: effect.payload)
        let root = try await stage.peer.send(inThread(["msgtype": "m.text", "body": effect.body, InteractiveCodec.contentKey: object]), to: stage.room)
        // An update can't be in the thread too (one relation per event): it references the root from the main timeline.
        try await stage.peer.send(Self.update(root: root), type: Self.updateType, to: stage.room)
        try await stage.peer.send(inThread(["msgtype": "m.text", "body": "after \(tag)"]), to: stage.room)

        let thread = try await MatrixTimelinePort(session: stage.session).openThread(room: stage.room, rootEvent: try EventID(topic))
        defer { Task { await thread.close() } }
        let threadMirror = TimelineMirror(thread.items())
        _ = try await threadMirror.wait(seconds: 60, "the thread with every reply") { mirror in
            mirror.shows("before \(tag)") && mirror.shows("after \(tag)") && !mirror.interactiveEvents().isEmpty ? true : nil
        }
        let inThreadObject = try #require(threadMirror.interactiveEvents().first { $0.eventID?.rawValue == root }?.interactive)
        #expect(inThreadObject.role == .root && EffectModule.decode(inThreadObject)?.text == "thread-\(tag)")

        _ = try await stage.mirror.wait(seconds: 60, "the room still follows: the update and a later message") { mirror in
            mirror.interactiveEvents().contains { $0.interactive?.role == .update && $0.interactive?.relatesTo?.rawValue == root } ? true : nil
        }
        try await stage.peer.send("main \(tag)", to: stage.room)
        _ = try await stage.mirror.wait(seconds: 60, "a later main-timeline message") { $0.shows("main \(tag)") ? true : nil }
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
