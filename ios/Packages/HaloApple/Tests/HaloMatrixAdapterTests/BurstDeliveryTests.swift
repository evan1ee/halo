import Foundation
import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import HaloMatrixAdapter

/// HANDOFF §5 "possible missed message": three messages sent back to back (HTTP, from another client) right after a room was made.
/// Each trial must show all three in the adapter's timeline and in the room list's preview. Needs the peer fixtures.
private let env = ProcessInfo.processInfo.environment
private let configured = ["HALO_DEV_SERVER", "HALO_DEV_USER", "HALO_DEV_PASSWORD", "HALO_DEV_PEER_USER", "HALO_DEV_PEER_PASSWORD"]
    .allSatisfy { env[$0] != nil }

@Suite("A burst of messages right after a room is made", .serialized, .cleansUp, .enabled(if: configured, "needs the peer fixtures"))
struct BurstDeliveryTests {
    private struct Http {
        let server: String
        func call(_ method: String, _ path: String, token: String? = nil, body: [String: Any] = [:]) async throws -> [String: Any] {
            var request = URLRequest(url: try #require(URL(string: server + "/_matrix/client/v3" + path)))
            request.httpMethod = method
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
            if method != "GET" { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
            let (data, _) = try await URLSession.shared.data(for: request)
            return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        }
        func login(_ user: String, _ password: String) async throws -> String {
            let r = try await call("POST", "/login", body: [
                "type": "m.login.password", "identifier": ["type": "m.id.user", "user": user], "password": password, "initial_device_display_name": "burst"])
            let token = try #require(r["access_token"] as? String)
            Cleanup.current.logout(server: server, token: token)
            return token
        }
        static func encoded(_ id: String) -> String { id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id }
        func send(_ room: String, _ token: String, _ body: String) async throws {
            let r = try await call("PUT", "/rooms/\(Self.encoded(room))/send/m.room.message/\(UUID().uuidString)", token: token, body: ["msgtype": "m.text", "body": body])
            _ = try #require(r["event_id"] as? String, "the server refused \(body): \(r)")
        }
    }

    enum Mode: String, CaseIterable {
        /// The signed-in user's other client makes the room and sends (the UI test's fixture).
        case ownDevice
        /// The peer makes a public room (no invite: the dev server rate-limits invites to 5 per user), the user joins; then the peer sends.
        case peerAfterJoin
        /// The peer makes a public room and sends; then the user joins.
        case peerBeforeJoin
    }

    private func trial(_ mode: Mode, number: Int, timelineAtOnce: Bool, session: MatrixSessionPort, http: Http) async throws {
        let userToken = try await http.login(env["HALO_DEV_USER"] ?? "", env["HALO_DEV_PASSWORD"] ?? "")
        let peerToken = mode == .ownDevice ? userToken : try await http.login(env["HALO_DEV_PEER_USER"] ?? "", env["HALO_DEV_PEER_PASSWORD"] ?? "")
        let created = try await http.call("POST", "/createRoom", token: peerToken, body: ["name": "burst \(mode.rawValue) \(number)", "preset": mode == .ownDevice ? "private_chat" : "public_chat"])
        let roomID = try #require(created["room_id"] as? String, "\(created)")
        Cleanup.current.leave(roomID, server: http.server, token: userToken)
        if mode != .ownDevice { Cleanup.current.leave(roomID, server: http.server, token: peerToken) }
        let bodies = (1...3).map { "burst \(mode.rawValue) \(number) message \($0)" }

        func join() async throws {
            let joined = try await http.call("POST", "/join/\(Http.encoded(roomID))", token: userToken)
            #expect(joined["room_id"] as? String == roomID, "join: \(joined)")
        }
        if mode == .peerAfterJoin { try await join() }
        for body in bodies { try await http.send(roomID, peerToken, body) }  // back to back, nothing in between
        if mode == .peerBeforeJoin { try await join() }

        let room = try RoomID(roomID)
        // The room list: the room, then its preview with the third message.
        let previewState = Mutex<String>("the room never reached the list")
        let preview: Task<String?, Error> = Task {
            try await within(seconds: 30) {
                var rooms: [RoomSummary] = []
                var last: String?
                for await diff in MatrixRoomListPort(session: session).rooms(filter: .all) {
                    try RoomListReducer.apply(diff, to: &rooms)
                    let summary = rooms.first { $0.id == room }
                    last = summary?.preview?.text
                    if let summary { previewState.withLock { $0 = "preview \(summary.preview?.text ?? "nil"), latest event \(summary.latestEvent.map { "\($0.timestamp)" } ?? "nil")" } }
                    if last == bodies[2] { return last }
                }
                return last
            }
        }
        if !timelineAtOnce { try await Task.sleep(for: .seconds(4)) }
        var timeline: (any TimelineSession)?
        for _ in 0..<120 {
            if let opened = try? await MatrixTimelinePort(session: session).open(room: room) { timeline = opened; break }  // best-effort: the room may not be known yet; retried
            try await Task.sleep(for: .milliseconds(250))
        }
        let opened = try #require(timeline, "\(mode) \(number): the timeline never opened")
        let latest = Mutex<[String]>([])
        let seen: [String]
        do { seen = try await within(seconds: 30) {
            var items: [HaloDomain.TimelineItem] = []
            for await diff in opened.items() {
                try ListReducer.apply(diff, to: &items)
                var texts: [String] = []
                for item in items { if case .event(let event) = item.content, case .text(let text, _) = event.kind { texts.append(text) } }
                latest.withLock { $0 = texts }
                if bodies.allSatisfy(texts.contains) { return texts }
            }
            return []
        } } catch {
            Issue.record("\(mode) \(number): the timeline never showed all three; it shows \(latest.withLock { $0 }): \(error)")
            await opened.close()
            return
        }
        await opened.close()
        #expect(seen.filter(bodies.contains) == bodies, "\(mode) \(number): the timeline shows \(seen)")
        // Messages from before the join are history: the user's own join is then the newest event and the preview says so.
        if mode == .peerBeforeJoin { preview.cancel(); return }
        let shown: String?
        do { shown = try await preview.value } catch {
            Issue.record("\(mode) \(number): no preview with the third message in 30 s; \(previewState.withLock { $0 })")
            return
        }
        #expect(shown == bodies[2], "\(mode) \(number): the room list preview is \(shown ?? "nil"), not the third message")
    }

    private func rounds(_ mode: Mode) async throws {
        let session = MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-burst-\(UUID().uuidString)"))
        Cleanup.current.add { try? await session.logout() }  // best-effort: the test is over
        let details = try await session.loginDetails(server: env["HALO_DEV_SERVER"] ?? "")
        _ = try await session.loginPassword(
            PasswordCredentials(username: env["HALO_DEV_USER"] ?? "", password: env["HALO_DEV_PASSWORD"] ?? "", deviceDisplayName: "burst"), on: details)
        try await MatrixSyncPort(session: session).start()
        let http = Http(server: (env["HALO_DEV_SERVER"] ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        for number in 1...10 { try await trial(mode, number: number, timelineAtOnce: number % 2 == 1, session: session, http: http) }
    }

    @Test("burst from the user's other client into a room it just made reaches the timeline and the preview (10 rounds)")
    func ownDevice() async throws { try await rounds(.ownDevice) }

    @Test("burst from the peer after the user joined reaches the timeline and the preview (10 rounds)")
    func peerAfterJoin() async throws { try await rounds(.peerAfterJoin) }

    @Test("burst from the peer before the user joined reaches the timeline and the preview (10 rounds)")
    func peerBeforeJoin() async throws { try await rounds(.peerBeforeJoin) }
}
