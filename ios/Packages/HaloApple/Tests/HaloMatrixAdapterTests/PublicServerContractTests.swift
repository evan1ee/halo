import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment
private let publicConfigured =
    env["HALO_RUN_PUBLIC"] == "1"
    && ["HALO_PUBLIC_SERVER", "HALO_PUBLIC_USER", "HALO_PUBLIC_PASSWORD", "HALO_PUBLIC_PEER_USER", "HALO_PUBLIC_PEER_PASSWORD"]
        .allSatisfy { env[$0] != nil }

/// The adapter against the real public server (matrix.org) with two real test accounts, started by hand with
/// `scripts/public-test.sh` (docs/development/AUTONOMOUS_LOOP.md §6). They never run in prepush or CI: every test skips unless
/// `HALO_RUN_PUBLIC=1` and all five `HALO_PUBLIC_*` variables are set. The accounts are real and the server rate-limits, so the
/// suite is small, serialized, backs off on `M_LIMIT_EXCEEDED`, and leaves nothing behind: every session a test signs in is signed
/// out and every room it makes is left and forgotten, also after a failure (`.cleansUp`).
@Suite("Adapter against a public server (matrix.org)", .serialized, .cleansUp, .enabled(if: publicConfigured, "needs HALO_RUN_PUBLIC=1 and HALO_PUBLIC_* (scripts/public-test.sh)"))
struct PublicServerContractTests {
    private let server = env["HALO_PUBLIC_SERVER"] ?? ""
    private static let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==") ?? Data()

    // MARK: Tests

    @Test("Discovery from the server name, password sign-in, the first sync lists the account's rooms, sign-out revokes the token", .timeLimit(.minutes(4)))
    func signInSyncSignOut() async throws {
        let session = port()
        let server = server
        let details = try await retrying { try await session.loginDetails(server: server) }
        #expect(details.supportsPassword, "the server offers m.login.password")
        // No check for native sliding sync: Halo syncs classically (D74) and doesn't need it at sign-in (D81).
        #expect(details.homeserverURL.scheme == "https")

        let account = try await signIn(session, details, user: env["HALO_PUBLIC_USER"] ?? "", password: env["HALO_PUBLIC_PASSWORD"] ?? "")
        let sync = MatrixSyncPort(session: session)
        Cleanup.current.add { await sync.stop() }
        let statuses = sync.statuses()
        try await sync.start()
        try await within(seconds: 90) {
            for await status in statuses where status == .running { return }
            throw ContractViolation("sync never reported .running")
        }

        // What the server says the account is in shows up in the room list (nothing to wait for on an account without rooms).
        let joined = try await Self.joinedRooms(account)
        let list = MatrixRoomListPort(session: session)
        try await within(seconds: 90) {
            var rooms: [RoomSummary] = []
            for await diff in list.rooms(filter: .all) {
                try RoomListReducer.apply(diff, to: &rooms)
                if joined.allSatisfy({ id in rooms.contains { $0.id.rawValue == id } }) { return }
            }
            throw ContractViolation("the room list ended before showing the joined rooms")
        }

        #expect(try await Self.request("GET", "/account/whoami", account: account).0 == 200, "the new token works")
        await sync.stop()
        try await retrying { try await session.logout() }
        var status = 0
        for _ in 0..<5 {  // the identity service may take a moment to revoke
            status = try await Self.request("GET", "/account/whoami", account: account).0
            if status == 401 { break }
            try await Task.sleep(for: .seconds(2))
        }
        #expect(status == 401, "the old access token is refused after sign-out")
    }

    @Test("Two accounts: a private encrypted room, an invitation accepted, each side decrypts the other's message", .timeLimit(.minutes(6)))
    func encryptedConversation() async throws {
        let a = try await signedInAndSyncing(user: env["HALO_PUBLIC_USER"] ?? "", password: env["HALO_PUBLIC_PASSWORD"] ?? "")
        let b = try await signedInAndSyncing(user: env["HALO_PUBLIC_PEER_USER"] ?? "", password: env["HALO_PUBLIC_PEER_PASSWORD"] ?? "")

        let name = "Halo public contract \(UUID().uuidString.prefix(6))"
        let roomID = try await retrying { try await MatrixChatCreationPort(session: a.session).createRoom(name: name, invite: [b.account.userID]) }
        Self.leaveAtEnd(roomID.rawValue, a.account)
        Self.leaveAtEnd(roomID.rawValue, b.account)
        // The room's encryption state arrives with a sync.
        try await retry(seconds: 60) {
            let details = try await MatrixRoomPort(session: a.session).details(roomID)
            if !details.isEncrypted { throw ContractViolation("the room isn't shown as end-to-end encrypted") }
        }

        // B joins first: a message sent before it joined would not be readable to it, which is the correct behaviour and not the test.
        try await retrying { try await MatrixRoomPort(session: b.session).acceptInvite(roomID) }
        let timelineA = try await openTimeline(roomID, a.session)
        let timelineB = try await openTimeline(roomID, b.session)
        Cleanup.current.add {
            await timelineA.close()
            await timelineB.close()
        }
        let streamA = timelineA.items(), streamB = timelineB.items()

        let fromA = "from A \(UUID().uuidString.prefix(8))", fromB = "from B \(UUID().uuidString.prefix(8))"
        try await retrying { try await timelineA.send(text: fromA, mentions: []) }
        try await expectDecrypted(fromA, in: streamB, as: "B")
        try await retrying { try await timelineB.send(text: fromB, mentions: []) }
        try await expectDecrypted(fromB, in: streamA, as: "A")

        // Leaving and forgetting through the adapter is part of the test; the cleanup repeats it for a run that failed before.
        try await retrying { try await MatrixRoomPort(session: b.session).leave(roomID) }
        try await retrying { try await MatrixRoomPort(session: a.session).leave(roomID) }
    }

    @Test("An image uploaded to a room comes back through the authenticated media API", .timeLimit(.minutes(4)))
    func media() async throws {
        let a = try await signedInAndSyncing(user: env["HALO_PUBLIC_USER"] ?? "", password: env["HALO_PUBLIC_PASSWORD"] ?? "")
        let client = try await a.session.signedInClient()
        let name = "Halo public media \(UUID().uuidString.prefix(6))"
        let roomID = try RoomID(try await retrying {
            try await client.createRoom(request: CreateRoomParameters(name: name, isEncrypted: false, visibility: .private, preset: .privateChat))
        })
        Self.leaveAtEnd(roomID.rawValue, a.account)
        let timeline = try await openTimeline(roomID, a.session)
        Cleanup.current.add { await timeline.close() }
        let stream = timeline.items()
        let file = "public-\(UUID().uuidString.prefix(6)).png"
        try await retrying { try await timeline.sendImage(OutgoingImage(data: Self.png, filename: file, mimeType: "image/png", width: 1, height: 1)) }
        let sent: MediaAttachment? = try await within(seconds: 90) {
            var items: [HaloDomain.TimelineItem] = []
            for await diff in stream {
                try ListReducer.apply(diff, to: &items)
                for item in items {
                    if case .event(let event) = item.content, event.isOwn, event.eventID != nil, case .media(let attachment) = event.kind, attachment.body == file { return attachment }
                }
            }
            return nil
        }
        let attachment = try #require(sent)
        let source = try #require(attachment.source)

        // The bytes through the adapter, and the same file straight from the authenticated endpoint (MSC3916, /_matrix/client/v1/media).
        let content = try await retrying { try await MatrixMediaPort(session: a.session).content(source) }
        #expect(content == Self.png)
        let mxc = try #require(URL(string: try MediaSource.fromJson(json: source.token).url()))
        let (status, bytes) = try await Self.request("GET", "/media/download/\(mxc.host ?? "")\(mxc.path)", account: a.account, prefix: "/_matrix/client/v1")
        #expect(status == 200 && bytes == Self.png, "the authenticated download returns the uploaded bytes")
    }

    // MARK: A signed-in account

    private struct Account: Sendable {
        let userID: UserID
        let homeserver: URL
        let token: String
    }

    private struct Signed {
        let session: MatrixSessionPort
        let account: Account
    }

    private func port() -> MatrixSessionPort {
        let session = MatrixSessionPort(baseDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("halo-public-\(UUID().uuidString)"))
        Cleanup.current.add { try? await session.logout() }
        return session
    }

    /// Signs in through the adapter. The sign-out was registered first, so it runs last: the rooms are left while the token is good.
    private func signIn(_ session: MatrixSessionPort, _ details: ServerDetails, user: String, password: String) async throws -> Account {
        let stored = try await retrying {
            try await session.loginPassword(PasswordCredentials(username: user, password: password, deviceDisplayName: "Halo public contract"), on: details)
        }
        let payload = try JSONDecoder().decode(MatrixSessionPort.SessionPayload.self, from: stored.payload)
        let account = Account(userID: stored.userID, homeserver: details.homeserverURL, token: payload.accessToken)
        // Straight to the server too, so a port that failed to sign out leaves no device on the real account.
        Cleanup.current.add { _ = try? await Self.request("POST", "/logout", account: account, body: Data("{}".utf8)) }
        return account
    }

    private func signedInAndSyncing(user: String, password: String) async throws -> Signed {
        let session = port()
        let server = server
        let details = try await retrying { try await session.loginDetails(server: server) }
        let account = try await signIn(session, details, user: user, password: password)
        let sync = MatrixSyncPort(session: session)
        Cleanup.current.add { await sync.stop() }
        let statuses = sync.statuses()
        try await sync.start()
        try await within(seconds: 90) {
            for await status in statuses where status == .running { return }
            throw ContractViolation("sync never reported .running")
        }
        return Signed(session: session, account: account)
    }

    private func openTimeline(_ room: RoomID, _ session: MatrixSessionPort) async throws -> any TimelineSession {
        for _ in 0..<90 {  // the client knows a room once a sync delivered it
            if let opened = try? await MatrixTimelinePort(session: session).open(room: room) { return opened }
            try await Task.sleep(for: .seconds(1))
        }
        throw ContractViolation("the client never knew the room")
    }

    /// Waits for `text` sent by the other account to show as readable text (not as "unable to decrypt") in `stream`.
    private func expectDecrypted(_ text: String, in stream: AsyncStream<HaloDomain.TimelineDiff>, as who: String) async throws {
        try await within(seconds: 120) {
            var items: [HaloDomain.TimelineItem] = []
            for await diff in stream {
                try ListReducer.apply(diff, to: &items)
                for item in items {
                    if case .event(let event) = item.content, !event.isOwn, case .text(let body, _) = event.kind, body == text { return }
                }
            }
            throw ContractViolation("\(who) never saw the message decrypted")
        }
    }

    // MARK: Server calls (HTTP past the SDK; they back off on M_LIMIT_EXCEEDED)

    /// Leaves and forgets `room` as `account` when the test ends (a room already left or forgotten answers an error that is ignored).
    private static func leaveAtEnd(_ room: String, _ account: Account) {
        let id = room.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? room
        Cleanup.current.add {
            for step in ["leave", "forget"] { _ = try? await request("POST", "/rooms/\(id)/\(step)", account: account, body: Data("{}".utf8)) }
        }
    }

    private static func joinedRooms(_ account: Account) async throws -> [String] {
        let (status, data) = try await request("GET", "/joined_rooms", account: account)
        guard status == 200 else { throw ContractViolation("joined_rooms: HTTP \(status)") }
        return ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["joined_rooms"] as? [String] ?? []
    }

    /// One request with the account's token. An answer of 429 waits for `retry_after_ms` (with a ceiling) and asks again.
    private static func request(_ method: String, _ path: String, account: Account, prefix: String = "/_matrix/client/v3", body: Data? = nil) async throws -> (Int, Data) {
        let base = account.homeserver.absoluteString
        guard let url = URL(string: (base.hasSuffix("/") ? String(base.dropLast()) : base) + prefix + path) else { throw ContractViolation("bad URL") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("Bearer " + account.token, forHTTPHeaderField: "Authorization")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        for _ in 0..<8 {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 429 else { return (status, data) }
            let wait = (((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["retry_after_ms"] as? Int) ?? 2000
            try await Task.sleep(for: .milliseconds(min(max(wait, 500), 60_000) + 250))
        }
        throw ContractViolation("still rate limited after 8 attempts: \(method) \(path)")
    }

    /// Runs `operation`, and after a retryable network error (the adapter maps `M_LIMIT_EXCEEDED` to it) again, after a growing pause.
    private func retrying<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
        var pause = 3.0
        for _ in 0..<5 {
            do { return try await operation() } catch HaloError.network(retryable: true) {
                try await Task.sleep(for: .seconds(pause))
                pause = min(pause * 2, 40)
            }
        }
        return try await operation()
    }

    /// Runs `operation` again every second until it succeeds (a room's state arrives with a sync), for at most `seconds`.
    private func retry<T: Sendable>(seconds: Int, _ operation: @Sendable () async throws -> T) async throws -> T {
        for _ in 0..<seconds {
            if let value = try? await operation() { return value }
            try await Task.sleep(for: .seconds(1))
        }
        return try await operation()
    }
}
