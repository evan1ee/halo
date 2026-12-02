import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

private let env = ProcessInfo.processInfo.environment

/// Lists against the throwaway server (M23-7, ADR-0028): what a tick and an assignment do to the other account's chat list.
/// Run with `infra/test/run.sh interop`.
extension InteropTests {
    @Test("A tick changes neither unread nor the preview; an assignment highlights the assignee (IMV-5, IMV-7; encrypted)",
          .timeLimit(.minutes(5)))
    func interactiveListTickAndAssignment() async throws { try await listTickAndAssignment(encrypted: true) }

    @Test("The same in a clear room, where the server's counts count too (IMV-5, IMV-7; unencrypted)", .timeLimit(.minutes(5)))
    func interactiveListTickAndAssignmentClear() async throws { try await listTickAndAssignment(encrypted: false) }

    private func listTickAndAssignment(encrypted: Bool) async throws {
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
        func open(_ session: MatrixSessionPort) async throws -> (any TimelineSession, TimelineMirror) {
            var opened: (any TimelineSession)?
            for _ in 0..<60 where opened == nil {
                opened = try? await MatrixTimelinePort(session: session).open(room: room)  // best-effort: retried until the room has synced
                if opened == nil { try await Task.sleep(for: .milliseconds(500)) }
            }
            let timeline = try #require(opened)
            Cleanup.current.add { await timeline.close() }
            return (timeline, TimelineMirror(timeline.items()))
        }
        let reader = try await signIn("imv5-reader", as: user)
        let writer = try await signIn("imv5-writer", as: user + "peer")
        let readerID = try UserID(try await reader.signedInClient().userId())
        let writerID = try UserID(try await writer.signedInClient().userId())
        let (timeline, mirror) = try await open(writer)

        /// The reader's chat-list row for the room once `done` holds (or the last one seen after 60 s).
        func summary(_ what: String, until done: @escaping (RoomSummary) -> Bool) async throws -> RoomSummary {
            var last: RoomSummary?
            for _ in 0..<60 {
                var iterator = MatrixRoomListPort(session: reader).rooms(filter: .all).makeAsyncIterator()
                var items: [RoomSummary] = []
                if let diff = await iterator.next() { try? RoomListReducer.apply(diff, to: &items) }  // best-effort: polled again
                last = items.first { $0.id == room }
                if let last, done(last) { return last }
                try await Task.sleep(for: .seconds(1))
            }
            return try #require(last, "\(what): the room never showed in the reader's list")
        }

        let title = "Trip \(UUID().uuidString.prefix(6))"
        let list = ListModule.Root(title: title, mode: .todo, items: [.init(id: "aaaaaa", text: "Tickets"), .init(id: "bbbbbb", text: "Hotel")])
        let rootMessage = try ListModule.outgoingRoot(list)
        try await timeline.sendInteractive(rootMessage)
        let root = try await mirror.wait(seconds: 60, "the root, confirmed") { mirror in
            mirror.interactiveEvents().first { $0.isOwn && $0.interactive.flatMap(ListModule.decodeRoot)?.title == title }?.eventID
        }
        let afterRoot = try await summary("after the root") { $0.preview?.text.contains(title) == true && $0.read.sdk.unreadMessages >= 1 }
        #expect(afterRoot.preview?.text.contains(title) == true, "the root is the preview: \(String(describing: afterRoot.preview?.text))")

        struct Check: Encodable { let item: String; let checked: Bool }
        try await timeline.sendInteractive(try ListModule.outgoingOperation(.check, data: Check(item: "aaaaaa", checked: true), root: root, opID: "c-\(title)"))
        _ = try await mirror.wait(seconds: 60, "the tick, confirmed") { mirror in
            mirror.interactiveEvents().contains { $0.interactive?.opID == "c-\(title)" && $0.eventID != nil } ? true : nil
        }
        try await Task.sleep(for: .seconds(5))  // let the reader sync the tick
        let afterTick = try await summary("after the tick") { _ in true }
        #expect(afterTick.read.sdk.unreadMessages == afterRoot.read.sdk.unreadMessages, "IMV-5: a tick isn't an unread message")
        #expect(afterTick.read.sdk.unreadNotifications == afterRoot.read.sdk.unreadNotifications, "IMV-5: nor a notification")
        if encrypted {
            // The server's own count rises: its push rules can't look into an encrypted event. In an encrypted room the chat list
            // goes by the SDK's counts (ReadState E3b/E3c, R-01), as for a poll vote.
        } else {
            #expect(afterTick.read.server.notification == afterRoot.read.server.notification, "IMV-5: the server doesn't count a clear tick")
        }
        #expect(afterTick.preview?.text == afterRoot.preview?.text, "IMV-5: the preview stays the root: \(String(describing: afterTick.preview?.text))")

        let item = ListModule.reduce(list, creator: writerID, operations: []).items[1]
        let assignment = try ListModule.outgoingAssignment(item: item, to: readerID, assigneeName: "Reader", root: root, opID: "a-\(title)")
        try await timeline.sendInteractive(assignment)
        let afterAssign = try await summary("after the assignment") { $0.read.sdk.unreadMentions > afterTick.read.sdk.unreadMentions }
        #expect(afterAssign.read.sdk.unreadMentions == afterTick.read.sdk.unreadMentions + 1, "IMV-7: the assignee is mentioned")
        #expect(afterAssign.preview?.mentionsMe == true, "IMV-7: the preview marks it as mentioning the assignee")
        if !encrypted {
            let highlighted = try await summary("the server's highlight") { $0.read.server.highlight > afterTick.read.server.highlight }
            #expect(highlighted.read.server.highlight == afterTick.read.server.highlight + 1, "IMV-7: the server highlights it (E3a)")
        }
        // Encrypted: the server can't highlight a mention it can't read; the SDK's mention count is what the chat list shows (E3b).
    }

    @Test("After a sync gap a loaded list root has all its later updates, and two accounts converge after offline ticks (IMV-6; encrypted)",
          .timeLimit(.minutes(8)))
    func interactiveListConvergesAfterAGap() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let http = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await http.logout() }
        let room = try await http.makeEncryptedRoom()
        let joiner = try await TestPeer(server: direct, user: user, password: password)
        try await joiner.join(room)
        await joiner.logout()

        func signIn(_ name: String, as account: String) async throws -> (MatrixSessionPort, SyncFollower) {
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
            return (session, sync)
        }
        func open(_ session: MatrixSessionPort) async throws -> (any TimelineSession, TimelineMirror) {
            var opened: (any TimelineSession)?
            for _ in 0..<60 where opened == nil {
                opened = try? await MatrixTimelinePort(session: session).open(room: room)  // best-effort: retried until the room has synced
                if opened == nil { try await Task.sleep(for: .milliseconds(500)) }
            }
            let timeline = try #require(opened)
            Cleanup.current.add { await timeline.close() }
            return (timeline, TimelineMirror(timeline.items()))
        }
        /// The list as a mirror reduces it, or nil while its root isn't loaded.
        func state(_ mirror: TimelineMirror, _ root: EventID) -> ListModule.State? {
            let events = mirror.interactiveEvents().compactMap { event -> InteractiveEvent? in
                guard let id = event.eventID, let sender = event.sender, let envelope = event.interactive else { return nil }
                return InteractiveEvent(eventID: id, sender: sender, timestamp: Int64(event.timestamp.timeIntervalSince1970 * 1_000), envelope: envelope)
            }
            guard case .list(let state) = InteractiveTimelineState(events)[root] else { return nil }
            return state
        }

        let (reader, readerSync) = try await signIn("imv6-reader", as: user)
        let (writer, _) = try await signIn("imv6-writer", as: user + "peer")
        let (writerTimeline, writerMirror) = try await open(writer)
        let (readerTimeline, readerMirror) = try await open(reader)

        let title = "Gap \(UUID().uuidString.prefix(6))"
        let list = ListModule.Root(title: title, mode: .checklist, items: [.init(id: "aaaaaa", text: "Tickets"), .init(id: "bbbbbb", text: "Hotel")])
        try await writerTimeline.sendInteractive(try ListModule.outgoingRoot(list))
        let root = try await writerMirror.wait(seconds: 60, "the root, confirmed") { mirror in
            mirror.interactiveEvents().first { $0.isOwn && $0.interactive.flatMap(ListModule.decodeRoot)?.title == title }?.eventID
        }
        _ = try await readerMirror.wait(seconds: 90, "the reader has the root") { state($0, root) }

        // The reader goes away from sync and ticks while away; the writer ticks, sends 200 messages (a limited sync), then adds.
        await readerSync.stop()
        struct Check: Encodable { let item: String; let checked: Bool }
        struct Add: Encodable { let item: ListModule.RootItem }
        try await readerTimeline.sendInteractive(try ListModule.outgoingOperation(.check, data: Check(item: "bbbbbb", checked: true), root: root, opID: "r-\(title)"))
        try await writerTimeline.sendInteractive(try ListModule.outgoingOperation(.check, data: Check(item: "aaaaaa", checked: true), root: root, opID: "w1-\(title)"))
        for index in 0..<200 { try await writerTimeline.send(text: "filler \(index) \(title)", mentions: []) }
        try await writerTimeline.sendInteractive(try ListModule.outgoingOperation(.add, data: Add(item: .init(id: "cccccc", text: "Passports")), root: root, opID: "w2-\(title)"))
        let expected = try await writerMirror.wait(seconds: 180, "the writer sees all three operations") { mirror -> ListModule.State? in
            guard let state = state(mirror, root), state.items.count == 3, state.checkedCount == 2 else { return nil }
            return state
        }

        try await readerSync.start()
        _ = try await readerMirror.wait(seconds: 120, "the reader catches up to the last operation") { mirror in
            mirror.interactiveEvents().contains { $0.interactive?.opID == "w2-\(title)" } ? true : nil
        }
        // IMV-6: whenever the root is loaded, every later update is too (never a root with a hole after it).
        print("imv6: root loaded right after the gap: \(state(readerMirror, root) != nil), rows: \(readerMirror.interactiveEvents().count)")
        if let loaded = state(readerMirror, root) {
            #expect(loaded.items.map(\.text) == expected.items.map(\.text) && loaded.checkedCount == 2,
                    "IMV-6: a loaded root has all its later updates: \(loaded.items.map { ($0.text, $0.isChecked) })")
        }
        // Scrolling back to the root (if the gap dropped it) gives the same list on both accounts.
        for _ in 0..<40 where state(readerMirror, root) == nil {
            _ = try await readerTimeline.paginateBackwards(count: 50)
            try await Task.sleep(for: .milliseconds(300))
        }
        let converged = try #require(state(readerMirror, root), "the root came back with older pages")
        #expect(converged.items.map(\.text) == expected.items.map(\.text))
        #expect(converged.items.map(\.isChecked) == expected.items.map(\.isChecked), "both accounts converge after offline ticks")
        #expect(converged.items.map(\.isChecked) == [true, true, false])
    }
}

extension InteropTests {
    @Test("Two accounts add expenses and a settlement to one ledger and reach the same balances (M23-8; encrypted)", .timeLimit(.minutes(5)))
    func interactiveLedgerTwoAccounts() async throws {
        let user = env["HALO_FAULT_USER"] ?? "", password = env["HALO_FAULT_PASSWORD"] ?? ""
        let direct = env["HALO_FAULT_DIRECT"] ?? "", server = env["HALO_FAULT_SERVER"] ?? ""
        let http = try await TestPeer(server: direct, user: user + "peer", password: password)
        Cleanup.current.add { await http.logout() }
        let room = try await http.makeEncryptedRoom()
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
        func open(_ session: MatrixSessionPort) async throws -> (any TimelineSession, TimelineMirror) {
            var opened: (any TimelineSession)?
            for _ in 0..<60 where opened == nil {
                opened = try? await MatrixTimelinePort(session: session).open(room: room)  // best-effort: retried until the room has synced
                if opened == nil { try await Task.sleep(for: .milliseconds(500)) }
            }
            let timeline = try #require(opened)
            Cleanup.current.add { await timeline.close() }
            return (timeline, TimelineMirror(timeline.items()))
        }
        func ledger(_ mirror: TimelineMirror, _ root: EventID) -> LedgerModule.State? {
            let events = mirror.interactiveEvents().compactMap { event -> InteractiveEvent? in
                guard let id = event.eventID, let sender = event.sender, let envelope = event.interactive else { return nil }
                return InteractiveEvent(eventID: id, sender: sender, timestamp: Int64(event.timestamp.timeIntervalSince1970 * 1_000), envelope: envelope)
            }
            guard case .ledger(let state) = InteractiveTimelineState(events)[root] else { return nil }
            return state
        }

        let ann = try await signIn("ledger-ann", as: user)
        let bob = try await signIn("ledger-bob", as: user + "peer")
        let annID = try UserID(try await ann.signedInClient().userId()), bobID = try UserID(try await bob.signedInClient().userId())
        let (annTimeline, annMirror) = try await open(ann)
        let (bobTimeline, bobMirror) = try await open(bob)
        let title = "Flat \(UUID().uuidString.prefix(6))"
        try await annTimeline.sendInteractive(try LedgerModule.outgoingRoot(.init(title: title, currency: "EUR")))
        let root = try await annMirror.wait(seconds: 60, "the ledger root") { mirror in
            mirror.interactiveEvents().first { $0.isOwn && $0.interactive.flatMap(LedgerModule.decodeRoot)?.title == title }?.eventID
        }
        _ = try await bobMirror.wait(seconds: 90, "Bob has the ledger") { ledger($0, root) }

        let both = [annID.rawValue, bobID.rawValue]
        try await annTimeline.sendInteractive(try LedgerModule.outgoingExpense(
            .init(id: "rent01", payer: annID.rawValue, amountMinor: 100_001, description: "Rent", split: .equal(between: both)), root: root, opID: "a1-\(title)"))
        try await bobTimeline.sendInteractive(try LedgerModule.outgoingExpense(
            .init(id: "food01", payer: bobID.rawValue, amountMinor: 3_000, description: "Food",
                  split: .amounts([annID.rawValue: 2_000, bobID.rawValue: 1_000])), root: root, opID: "b1-\(title)"))
        try await bobTimeline.sendInteractive(try LedgerModule.outgoingSettlement(
            .init(id: "pay001", from: bobID.rawValue, to: annID.rawValue, amountMinor: 10_000), root: root, opID: "b2-\(title)"))
        // A void by someone who neither added it nor made the ledger is ignored by every client.
        struct VoidExpense: Encodable { let expense: String }
        try await bobTimeline.sendInteractive(OutgoingInteractive(role: .update, relatesTo: root, payload: try InteractiveCodec.encode(
            kind: .ledger, version: 1, op: "expense.void", opID: "b3-\(title)", data: VoidExpense(expense: "rent01"))))

        func settled(_ mirror: TimelineMirror) -> LedgerModule.State? {
            guard let state = ledger(mirror, root), state.entries.count == 3,
                  mirror.interactiveEvents().contains(where: { $0.interactive?.opID == "b3-\(title)" }) else { return nil }
            return state
        }
        let onAnn = try await annMirror.wait(seconds: 90, "Ann sees every entry", settled)
        let onBob = try await bobMirror.wait(seconds: 90, "Bob sees every entry", settled)
        #expect(onAnn == onBob, "both accounts reduce to the same ledger")
        // Rent 1000.01 split two ways: the extra cent goes to the lower user ID. Ann is owed Bob's share of the rent, owes 20.00 of
        // the food, and was paid 100.00: Ann = Bob's rent share − 2,000 − 10,000; Bob is the opposite.
        #expect(onAnn.balances.values.reduce(0, +) == 0)
        #expect(onAnn.entries.allSatisfy { !$0.isVoided }, "Bob may not void Ann's expense")
        let annIsLower = Array(annID.rawValue.utf8).lexicographicallyPrecedes(Array(bobID.rawValue.utf8))
        let bobRentShare: Int64 = annIsLower ? 50_000 : 50_001
        #expect(onAnn.balances[annID] == bobRentShare - 12_000, "Ann's balance: \(String(describing: onAnn.balances[annID]))")
        #expect(onAnn.balances[bobID] == -(bobRentShare - 12_000))
        #expect(onAnn.settleUp == [.init(from: bobID, to: annID, amountMinor: bobRentShare - 12_000)])
    }
}
