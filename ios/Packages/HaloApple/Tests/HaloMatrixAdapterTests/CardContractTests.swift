import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// Halo Cards against the throwaway server (V-CARD-1, ADR-0030): Ann issues a card to Bob through the collection's send port
/// (no open timeline), the whole lifecycle runs between two accounts — each step a notify-update — and both reduce the room's
/// events to the same completed card. A step from the wrong party is ignored by both. Bob also uses a second device (the same
/// account): it sees every step, sends a redeem at the same moment as his phone (one applies) and confirms; the server's relations
/// list every step, and the resync path reads one step on its own, decrypted (ADR-0030 resync). Run with
/// `infra/test/run.sh interop cardLifecycleEncrypted cardLifecycleClear`.
extension InteropTests {
    @Test("A card runs its whole lifecycle between two accounts and both agree (encrypted)", .timeLimit(.minutes(6)))
    func cardLifecycleEncrypted() async throws { try await cardLifecycle(encrypted: true) }

    @Test("The same in a clear room", .timeLimit(.minutes(6)))
    func cardLifecycleClear() async throws { try await cardLifecycle(encrypted: false) }

    private func cardLifecycle(encrypted: Bool) async throws {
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
        func card(_ mirror: TimelineMirror, _ root: EventID) -> CardModule.State? {
            let events = mirror.interactiveEvents().compactMap { event -> InteractiveEvent? in
                guard let id = event.eventID, let sender = event.sender, let envelope = event.interactive else { return nil }
                return InteractiveEvent(eventID: id, sender: sender, timestamp: Int64(event.timestamp.timeIntervalSince1970 * 1_000), envelope: envelope)
            }
            guard case .card(let state) = InteractiveTimelineState(events)[root] else { return nil }
            return state
        }

        let ann = try await signIn("card-ann", as: user)
        let bob = try await signIn("card-bob", as: user + "peer")
        let bobID = try UserID(try await bob.signedInClient().userId())
        let tablet = try await signIn("card-bob-tablet", as: user + "peer")
        let annMirror = try await open(ann)
        let bobMirror = try await open(bob)
        let tabletMirror = try await open(tablet)
        let annSend = MatrixInteractiveSendPort(session: ann, identities: FakeIdentityChanges()), bobSend = MatrixInteractiveSendPort(session: bob, identities: FakeIdentityChanges())
        let tabletSend = MatrixInteractiveSendPort(session: tablet, identities: FakeIdentityChanges())

        let title = "Breakfast \(UUID().uuidString.prefix(6))"
        let root = CardModule.Root(cardID: UUID().uuidString.lowercased(), template: "breakfast_in_bed", category: .experience, title: title,
                                   description: "Pancakes", art: .init(template: "sunrise", emoji: "🥞"), recipient: bobID, expiresAt: nil)
        try await annSend.send(try CardModule.outgoingRoot(root, recipientName: "Bob"), to: room)
        let rootID = try await annMirror.wait(seconds: 60, "the card root") { mirror in
            mirror.interactiveEvents().first { $0.isOwn && $0.interactive.flatMap(CardModule.decodeRoot)?.title == title }?.eventID
        }
        let issued = try await bobMirror.wait(seconds: 90, "Bob has the card") { card($0, rootID) }
        _ = try await tabletMirror.wait(seconds: 90, "Bob's second device has the card") { card($0, rootID) }
        #expect(issued.phase == .issued && issued.recipient == bobID)

        func step(_ op: CardModule.Op, by port: MatrixInteractiveSendPort, counterpart: UserID, note: String? = nil, waitFor phase: CardModule.Phase) async throws {
            try await port.send(try CardModule.outgoingOperation(op, title: title, note: note, counterpart: counterpart, rootEvent: rootID,
                                                                 opID: UUID().uuidString.lowercased()), to: room)
            _ = try await annMirror.wait(seconds: 90, "Ann sees \(op)") { mirror in card(mirror, rootID).flatMap { $0.phase == phase ? $0 : nil } }
            _ = try await bobMirror.wait(seconds: 90, "Bob sees \(op)") { mirror in card(mirror, rootID).flatMap { $0.phase == phase ? $0 : nil } }
            _ = try await tabletMirror.wait(seconds: 90, "Bob's second device sees \(op)") { mirror in card(mirror, rootID).flatMap { $0.phase == phase ? $0 : nil } }
        }
        let annID = issued.issuer
        try await step(.accept, by: bobSend, counterpart: annID, waitFor: .accepted)
        // Ann may not redeem her own card: every reader ignores it, and the card stays accepted.
        try await annSend.send(try CardModule.outgoingOperation(.redeem, title: title, note: nil, counterpart: bobID, rootEvent: rootID,
                                                                opID: "forged-\(title)"), to: room)
        // Bob's two devices redeem at the same moment: both events arrive, one applies (protocol order), the other is ignored.
        func redeem(_ port: MatrixInteractiveSendPort, _ note: String) async throws {
            try await port.send(try CardModule.outgoingOperation(.redeem, title: title, note: note, counterpart: annID, rootEvent: rootID,
                                                                 opID: UUID().uuidString.lowercased()), to: room)
        }
        async let fromPhone: Void = redeem(bobSend, "Saturday?")
        async let fromTablet: Void = redeem(tabletSend, "Sunday?")
        _ = try await (fromPhone, fromTablet)
        for (mirror, name) in [(annMirror, "Ann"), (bobMirror, "Bob"), (tabletMirror, "Bob's second device")] {
            _ = try await mirror.wait(seconds: 90, "\(name) sees both redeems") { mirror in
                card(mirror, rootID).flatMap { $0.phase == .redeemed && $0.ignoredOperations.count == 2 ? $0 : nil }
            }
        }
        try await step(.fulfill, by: annSend, counterpart: bobID, waitFor: .fulfilled)
        try await step(.dispute, by: bobSend, counterpart: annID, waitFor: .redeemed)
        try await step(.fulfill, by: annSend, counterpart: bobID, waitFor: .fulfilled)
        try await step(.confirm, by: tabletSend, counterpart: annID, waitFor: .completed)

        let onAnn = try #require(card(annMirror, rootID)), onBob = try #require(card(bobMirror, rootID))
        let onTablet = try #require(card(tabletMirror, rootID))
        #expect(onAnn == onBob && onBob == onTablet, "both accounts and both of Bob's devices reduce to the same card")
        #expect(onAnn.history.map(\.op) == [.accept, .redeem, .fulfill, .dispute, .fulfill, .confirm])
        #expect(["Saturday?", "Sunday?"].contains(onAnn.history[1].note ?? ""))
        #expect(onAnn.ignoredOperations.count == 2, "Ann's forged redeem and the second device's redeem are ignored")
        // Every step is a visible message: it mentions the other party and keeps its row (not a hidden update).
        let steps = bobMirror.interactiveEvents().filter { $0.interactive?.relatesTo == rootID }
        #expect(steps.count == 8 && steps.allSatisfy { $0.interactive?.role == .notifyUpdate })

        // The issuer edits the card message with another card object at the edit's top level (Matrix lets a sender edit their own
        // message; a modified client could): the card keeps its original payload, so it can't be changed after the other party acted.
        if !encrypted {
            let raw = try await TestPeer(server: direct, user: user, password: password)
            let forged = CardModule.Root(cardID: root.cardID, template: root.template, category: .experience, title: "Forged", description: nil,
                                         art: root.art, recipient: annID, expiresAt: 1)
            let object = try JSONSerialization.jsonObject(with: try CardModule.outgoingRoot(forged, recipientName: "Ann").payload)
            try await raw.send([
                "msgtype": "m.text", "body": "* Forged", InteractiveCodec.contentKey: object,
                "m.new_content": ["msgtype": "m.text", "body": "Forged", InteractiveCodec.contentKey: object],
                "m.relates_to": ["rel_type": "m.replace", "event_id": rootID.rawValue],
            ], to: room)
            await raw.logout()
            for mirror in [annMirror, bobMirror] {
                _ = try await mirror.wait(seconds: 90, "the edit arrives") { mirror in
                    mirror.interactiveEvents().first { $0.eventID == rootID }.flatMap { event -> Bool? in
                        if case .text(_, isEdited: true) = event.kind { return true } else { return nil }
                    }
                }
                let kept = try #require(card(mirror, rootID))
                #expect(kept == onAnn && kept.root.title == title, "the edit doesn't change the card")
            }
        }

        // Resync (ADR-0030): the server's relations list every step, also in an encrypted room, and one step read on its own is
        // decrypted with its card object, as the index repair reads it.
        let source = MatrixMessageIndexSource(session: tablet)
        let related = try await source.references(to: rootID, in: room)
        #expect(Set(related) == Set(steps.compactMap(\.eventID)))
        let confirmID = try #require(steps.first { $0.interactive?.op == "confirm" }?.eventID)
        let slice = try await source.history(in: room, from: confirmID, pages: 0)
        #expect(slice.entries.first { $0.event == confirmID }?.interactive?.op == "confirm")
        await source.endBatch()
    }
}
