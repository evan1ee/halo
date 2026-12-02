import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// LifeShare against the throwaway server (ADR-0029, LIFESHARE §12): a `one.mbm.halo.life.*` message goes through the SDK's
/// send queue, shows as a card from its local echo on, arrives intact at another account, and reads as text in the chat list.
/// Run with `infra/test/run.sh interop LifeShareContract`.
extension InteropTests {
    @Test("A sleep snapshot round-trips through the send queue to another account (encrypted)", .timeLimit(.minutes(5)))
    func lifeShareRoundTripEncrypted() async throws { try await lifeShareRoundTrip(encrypted: true) }

    @Test("The same in a clear room", .timeLimit(.minutes(5)))
    func lifeShareRoundTripClear() async throws { try await lifeShareRoundTrip(encrypted: false) }

    private func lifeShareRoundTrip(encrypted: Bool) async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let http = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await http.logout() }
        let room = encrypted ? try await http.makeEncryptedRoom() : try await http.makeRoom()
        let joiner = try await TestPeer(server: direct, user: user, password: password)
        try await joiner.join(room)
        await joiner.logout()

        func signIn(_ name: String, as account: String) async throws -> MatrixSessionPort {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("halo-\(name)-\(UUID().uuidString)")
            Cleanup.current.add { try? FileManager.default.removeItem(at: folder) }  // best-effort: test cleanup
            let session = MatrixSessionPort(baseDirectory: folder)
            let details = try await session.loginDetails(server: server)
            _ = try await session.loginPassword(PasswordCredentials(username: account, password: password, deviceDisplayName: name), on: details)
            let sync = SyncFollower(MatrixSyncPort(session: session))
            try await sync.start()
            Cleanup.current.add {
                await sync.stop()
                try? await session.logout()  // best-effort: test cleanup
            }
            return session
        }
        func open(_ session: MatrixSessionPort) async throws -> TimelineMirror {
            var opened: (any TimelineSession)?
            for _ in 0..<60 where opened == nil {
                opened = try? await MatrixTimelinePort(session: session).open(room: room)  // best-effort: retried until the room has synced
                if opened == nil { try await Task.sleep(for: .milliseconds(500)) }
            }
            let timeline = try #require(opened)
            Cleanup.current.add { await timeline.close() }
            return TimelineMirror(timeline.items())
        }
        let reader = try await signIn("life-reader", as: user)
        let writer = try await signIn("life-writer", as: user + "peer")
        let writerMirror = try await open(writer)
        let readerMirror = try await open(reader)

        let day = try #require(LocalDay(year: 2026, month: 12, day: 3))
        let start = Date(timeIntervalSince1970: 1_796_253_300), end = start.addingTimeInterval(7 * 3_600 + 50 * 60)
        let sleep = SleepSummary(start: start, end: end, asleepMinutes: 450, awakeMinutes: 20, deepMinutes: 95, remMinutes: 108, coreMinutes: 247,
                                 segments: [SleepSegment(stage: .core, start: start, end: start.addingTimeInterval(3_600)),
                                            SleepSegment(stage: .deep, start: start.addingTimeInterval(3_600), end: end)])
        let snapshot = LifeSnapshot(id: .day(.sleep, day), createdAt: end, timeZoneID: "Asia/Singapore", day: day, payload: .sleep(sleep))
        let content = try LifeShareCodec.encodeContent(snapshot)
        let body = LifeFallbackText.body(for: snapshot)

        try await MatrixLifeSharePort(session: writer).send(content: content, to: room)

        // The sender's own row is a card from the local echo on (no text-to-card flash), and once confirmed.
        let ownCard = try await writerMirror.wait(seconds: 30, "the own card") { mirror in mirror.lifeEvents().first { $0.isOwn } }
        #expect(ownCard.life == .snapshot(snapshot))
        let confirmed = try await writerMirror.wait(seconds: 60, "the own card, confirmed") { mirror in
            mirror.lifeEvents().first { $0.isOwn && $0.eventID != nil }
        }
        #expect(confirmed.life == .snapshot(snapshot))
        #expect(confirmed.kind == .text(body, isEdited: false), "the row's text is the readable body")

        // The other account reads the same snapshot, decrypted.
        let received = try await readerMirror.wait(seconds: 60, "the reader's card") { mirror in mirror.lifeEvents().first { !$0.isOwn } }
        #expect(received.life == .snapshot(snapshot))
        #expect(received.eventType == "m.room.message")

        // The chat list shows the body, as any other client would.
        var preview: String?
        for _ in 0..<30 where preview?.contains("Slept") != true {
            var iterator = MatrixRoomListPort(session: reader).rooms(filter: .all).makeAsyncIterator()
            var items: [RoomSummary] = []
            if let diff = await iterator.next() { try? RoomListReducer.apply(diff, to: &items) }  // best-effort: polled again
            preview = items.first { $0.id == room }?.preview?.text
            if preview?.contains("Slept") != true { try await Task.sleep(for: .seconds(1)) }
        }
        #expect(preview?.contains("Slept 7h 30m") == true, "the preview is the body: \(String(describing: preview))")
    }
}
