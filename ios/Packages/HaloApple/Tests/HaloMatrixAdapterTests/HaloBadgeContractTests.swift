import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// Halo Badge against the throwaway server (ADR-0033): the room creator (power level 100) sets badges up, creates one and awards it
/// to a member in an encrypted room; the member reads the award decrypted, accepts, and the homeserver itself refuses the member's
/// attempt to write an anchor. Run with `infra/test/run.sh interop haloBadgeEncrypted`.
extension InteropTests {
    @Test("A badge awarded in an encrypted room is accepted by its recipient, and only an admin can anchor", .timeLimit(.minutes(6)))
    func haloBadgeEncrypted() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let creator = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await creator.logout() }
        let room = try await creator.makeEncryptedRoom()
        let joiner = try await TestPeer(server: direct, user: user, password: password)
        try await joiner.join(room)
        await joiner.logout()

        let adminSession = try await coinSession("badge-admin", as: user + "peer", password: password, server: server)
        let memberSession = try await coinSession("badge-member", as: user, password: password, server: server)
        _ = try await coinRoom(adminSession, room)
        _ = try await coinRoom(memberSession, room)
        let memberID = try UserID(try await memberSession.signedInClient().userId())

        let adminTransport = MatrixHaloBadgeTransport(session: adminSession), memberTransport = MatrixHaloBadgeTransport(session: memberSession)
        let admin = HaloBadgeService(transport: adminTransport, outbox: FakeHaloBadgeOutbox(), identities: FakeIdentityChanges())
        let member = HaloBadgeService(transport: memberTransport, outbox: FakeHaloBadgeOutbox(), identities: FakeIdentityChanges())

        #expect(await adminTransport.canSetUp(in: room))
        #expect(await memberTransport.canAdminister(in: room) == false)
        try await admin.setUp(in: room)
        let levels = try #require(try await creator.state("m.room.power_levels", key: "", in: room))
        #expect((levels["events"] as? [String: Any])?[HaloBadgeEventType.anchor] as? Int == 100)
        // The rest of the content was kept (room v12 lists no creator in `users`, so check the thresholds).
        #expect(levels["state_default"] != nil && levels["events_default"] != nil)
        #expect((levels["events"] as? [String: Any])?["m.room.name"] != nil)

        let badge = try await admin.createBadge(name: "Night Owl", description: "Late-night help",
                                                artwork: .template(HaloBadgeTemplate(shape: .medal, material: .gold, symbol: "moon.stars")), in: room)
        try await poll("the member is visible to the admin") { try await adminTransport.members(of: room).contains(memberID) }
        // The definition and its anchor reach the admin's own device by sync, a moment after the send.
        try await poll("the admin sees the new badge") { try await admin.snapshot(of: room).state.badges[badge] != nil }
        try await admin.award(badge, to: [memberID], message: "Thank you for the late nights", in: room)

        // On the wire the award is encrypted and the anchor carries only an ID and a hash.
        let wire = try await creator.events(in: room)
        #expect(wire.contains { $0["type"] as? String == HaloBadgeEventType.award.rawValue } == false)
        let anchors = wire.filter { $0["type"] as? String == HaloBadgeEventType.anchor }
        #expect(anchors.count == 2)
        #expect(anchors.allSatisfy { ($0["content"] as? [String: Any]).map { Set($0.keys) } == ["v", "event_id", "hash"] })

        var pending: HaloBadgeGrant?
        try await poll("the member reads the award decrypted") {
            pending = try await member.snapshot(of: room).pending.first
            return pending?.message == "Thank you for the late nights"
        }
        let grant = try #require(pending)
        #expect(grant.definition.definition.name == "Night Owl")

        // A modified client: the member anchors an award of their own. The homeserver refuses (power level 100 required).
        await #expect(throws: HaloError.forbidden) {
            try await memberTransport.anchor(.award(awardID: "award_forged"), event: grant.awardEventID, hash: String(repeating: "a", count: 64), in: room)
        }

        try await member.respond(.accept, to: grant)
        try await poll("the admin sees the acceptance") {
            try await admin.snapshot(of: room).state.grants.first?.status == .accepted
        }
        #expect(try await member.snapshot(of: room).shelf.current.map(\.badgeID) == [badge])
        // What the Badge Collection filters chats by, from the device's room state.
        #expect(await member.hasRecords(in: room))
    }

    private func poll(_ what: String, _ done: () async throws -> Bool) async throws {
        for _ in 0..<60 {
            if (try? await done()) == true { return }  // best-effort: retried until sync delivers
            try await Task.sleep(for: .milliseconds(500))
        }
        Issue.record("timed out waiting for \(what)")
        throw HaloError.internal(code: "BADGE_TEST_TIMEOUT")
    }
}
