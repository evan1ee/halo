import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// Scheduled Send against a real server with delayed events on (ADR-0042): `infra/test/run.sh scheduled`.
@Suite("Scheduled Send", .serialized, .cleansUp, .enabled(if: TestServer.configured, "needs infra/test/run.sh scheduled"))
struct ScheduledSendContractTests {
    /// Two accounts on the SDK that share a chat; `me` talks through the fault proxy.
    private struct Stage {
        let proxy = ProxyControl()
        let me: MatrixSessionPort, peer: MatrixSessionPort
        let port: MatrixScheduledSendPort
        let room: RoomID
        let peerTimeline: any TimelineSession
        let peerView: TimelineMirror

        init(encrypted: Bool) async throws {
            try await proxy.heal()
            let user = env["HALO_FAULT_USER"] ?? ""
            async let mine = Self.signIn(user, server: env["HALO_FAULT_SERVER"] ?? "")
            async let theirs = Self.signIn(user + "peer", server: env["HALO_FAULT_DIRECT"] ?? "")
            (me, peer) = try await (mine, theirs)
            port = MatrixScheduledSendPort(session: me)
            let peer = peer, me = me
            let room = try await SearchServer(session: peer).makeRoom(encrypted: encrypted)
            // Not an invitation: the server allows only a few of those.
            try await SearchServer(session: peer).call("PUT", "rooms/\(room.rawValue)/state/m.room.join_rules/", ["join_rule": "public"])
            try await SearchServer(session: me).call("POST", "rooms/\(room.rawValue)/join", [:])
            for session in [me, peer] {
                try await SearchStage.wait(60, "both joined") {
                    guard let sdk = try? await session.room(room), sdk.membership() == .joined else { return false }
                    return (try? await sdk.members())?.len() == 2
                }
            }
            self.room = room
            peerTimeline = try await MatrixTimelinePort(session: peer).open(room: room)
            peerView = TimelineMirror(peerTimeline.items())
        }

        private static func signIn(_ user: String, server: String) async throws -> MatrixSessionPort {
            let session = MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-scheduled-\(UUID().uuidString)"))
            let details = try await session.loginDetails(server: server)
            _ = try await session.loginPassword(
                PasswordCredentials(username: user, password: env["HALO_FAULT_PASSWORD"] ?? "", deviceDisplayName: "scheduled"), on: details)
            Cleanup.current.add { try? await session.logout() }
            try await session.startSync()
            return session
        }

        func message(_ text: String, in delay: TimeInterval, encrypted: Bool) -> ScheduledMessage {
            let now = Date()
            return ScheduledMessage(room: room, text: text, isEncrypted: encrypted, sendAt: now.addingTimeInterval(delay), requestedAt: now)
        }

        func schedule(_ message: ScheduledMessage) async throws -> ScheduledMessage {
            guard case .accepted(let id) = await port.schedule(message) else { throw ContractViolation("not accepted") }
            var scheduled = message
            scheduled.delayID = id
            scheduled.state = .scheduled
            return scheduled
        }
    }

    @Test("the server sends it at its time and the other person can read it; the chat proves it was sent", .timeLimit(.minutes(2)), arguments: [true, false])
    func sends(encrypted: Bool) async throws {
        let stage = try await Stage(encrypted: encrypted)
        let limits = try #require(try await stage.port.limits())
        #expect(limits.maximumDelay == 30 * 86_400 && limits.maximumWaiting == 100)
        #expect(try await stage.port.isEncrypted(stage.room) == encrypted)

        let text = "Good morning \(UUID().uuidString)"
        let message = try await stage.schedule(stage.message(text, in: 4, encrypted: encrypted))
        let id = try #require(message.delayID)
        let list = try await stage.port.waiting()
        #expect(list.contains(WaitingDelayedEvent(delayID: id, room: stage.room, delayMilliseconds: message.delayMilliseconds)))
        #expect(try await stage.port.proof(of: message, known: []) == .absent && !stage.peerView.shows(text), "nothing before its time")
        // Messages sent after scheduling and before its time move the encryption on; it must stay readable.
        try await MatrixTimelinePort(session: stage.me).open(room: stage.room).send(text: "in between", mentions: [])

        try await SearchStage.wait(30, "the message at the other person") { stage.peerView.shows(text) }
        #expect(try await stage.port.proof(of: message, known: []) == .sent)
        #expect(try await stage.port.waiting().isEmpty)
        #expect(try await stage.port.cancel(delayID: id) == false, "too late")

        let raw = try await SearchServer(session: stage.peer).call("GET", "rooms/\(stage.room.rawValue)/messages?dir=b&limit=20")
        let body = String(decoding: try JSONSerialization.data(withJSONObject: raw), as: UTF8.self)
        #expect(body.contains(text) != encrypted, "the server never sees the text of an encrypted chat")
    }

    @Test("a cancelled message is never sent; send now sends it at once", .timeLimit(.minutes(2)))
    func cancelAndSendNow() async throws {
        let stage = try await Stage(encrypted: true)
        let cancelled = try await stage.schedule(stage.message("cancelled", in: 4, encrypted: true))
        let early = try await stage.schedule(stage.message("sent now", in: 600, encrypted: true))
        #expect(try await stage.port.cancel(delayID: try #require(cancelled.delayID)))
        #expect(try await stage.port.sendNow(delayID: try #require(early.delayID)))
        try await SearchStage.wait(30, "the message sent now") { stage.peerView.shows("sent now") }
        try await Task.sleep(for: .seconds(5))
        #expect(!stage.peerView.shows("cancelled"))
        #expect(try await stage.port.proof(of: cancelled, known: []) == .absent)
        #expect(try await stage.port.proof(of: early, known: []) == .sent)
    }

    @Test("the answer gets lost: the outcome is open, and the server's list finds the message", .timeLimit(.minutes(3)))
    func lostAnswer() async throws {
        let stage = try await Stage(encrypted: true)
        let message = stage.message("lost answer", in: 600, encrypted: true)
        try await stage.proxy.fault(["action": "lose", "path": "delay"])
        let outcome = await stage.port.schedule(message)
        try await stage.proxy.heal()
        #expect(outcome == .unclear)
        let list = try await stage.port.waiting()
        let step = ScheduledMessagePolicy.compare(message, with: list, known: [], now: Date())
        guard case .update(let found) = step else { throw ContractViolation("not recognised: \(step)") }
        #expect(found.state == .scheduled)
        #expect(list.filter { $0.room == stage.room }.count == 1, "the SDK's repeated requests scheduled it once")
        #expect(try await stage.port.cancel(delayID: try #require(found.delayID)))
    }

    @Test("removed from the chat before its time: the message isn't sent, and Halo can't claim it was", .timeLimit(.minutes(2)))
    func removed() async throws {
        let stage = try await Stage(encrypted: true)
        let message = try await stage.schedule(stage.message("from outside", in: 3, encrypted: true))
        let me = try await stage.me.signedInClient().userId()
        try await SearchServer(session: stage.peer).call("POST", "rooms/\(stage.room.rawValue)/kick", ["user_id": me])
        try await Task.sleep(for: .seconds(5))
        #expect(!stage.peerView.shows("from outside"))
        #expect(try await stage.port.waiting().isEmpty)
        #expect(try await stage.port.proof(of: message, known: []) != .sent)
        #expect(await stage.port.schedule(stage.message("again", in: 600, encrypted: true)) == .refused(.forbidden))
    }

    @Test("messages that came before it stay unread: rule E1b alone loses them, the server's count and marking bring them back",
          .timeLimit(.minutes(2)), arguments: [true, false])
    func unread(encrypted: Bool) async throws {
        let stage = try await Stage(encrypted: encrypted)
        let message = try await stage.schedule(stage.message("9 o'clock", in: 6, encrypted: encrypted))
        #expect(try await stage.port.hasUnreadMessages(in: stage.room) == false)
        for text in ["overnight 1", "overnight 2"] { try await stage.peerTimeline.send(text: text, mentions: []) }
        try await SearchStage.wait(30, "the scheduled message") { stage.peerView.shows("9 o'clock") }

        let rooms = RoomListCoordinator(port: MatrixRoomListPort(session: stage.me))
        let receipts = ReadReceiptCoordinator(port: MatrixReadMarkerPort(session: stage.me))
        let readState = ReadStateCoordinator(rooms: rooms, port: FakeBadgePort(), receipts: receipts)
        await readState.begin()
        await rooms.start()
        try await SearchStage.wait(30, "the chat list has the scheduled message") {
            await rooms.rooms.first { $0.id == stage.room }?.latestEvent?.senderIsSelf == true
        }
        try await Task.sleep(for: .seconds(2))
        await readState.reconcile()
        let before = try #require(await readState.roomStates[stage.room])
        #expect(!before.attention && before.reasons.contains(.ownLatest), "the reason for marking; if this changes, marking may not be needed")

        #expect(try await stage.port.proof(of: message, known: []) == .sent)
        #expect(try await stage.port.hasUnreadMessages(in: stage.room))
        try await receipts.markRoomUnread(stage.room)
        try await SearchStage.wait(30, "attention") { await readState.roomStates[stage.room]?.attention == true }
    }
}
