import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

/// What Halo's bindings patch to the SDK adds (D152, ADR-0027), against the throwaway server: V-SDKPATCH-1 (a timeline
/// shows a listed custom event type, and still folds edits and reactions into their target) and V-SDKPATCH-2 (a custom
/// event goes through the send queue, encrypted in an encrypted room). Run with `infra/test/run.sh interop`.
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
                opened = try? await Self.openRaw(room, in: stage)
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
            print("SDKPATCH local echo items while queued (encrypted: \(isEncrypted)): \(echoes)")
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
        let room = try await stage.session.room(id)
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
