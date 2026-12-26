import Foundation
import GRDB
import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import HaloPersistence

/// The `card_event` table of `SearchIndexStore` (ADR-0030, CARDS FR-C6): written by the search lanes, deleted with the message, read by party.
@Suite("SearchIndexStore cards")
struct SearchIndexCardTests {
    private final class Stage: Sendable {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-cards-\(UUID().uuidString)")
        let clock = Mutex(Date(timeIntervalSince1970: 2_000_000))
        let readable = Mutex(true)
        let cipher: FieldCipher
        init() throws { cipher = try FieldCipher(keyData: Data(repeating: 7, count: 32)) }
        func store() -> SearchIndexStore {
            SearchIndexStore(directory: directory, cipher: cipher, isReadable: { self.readable.withLock { $0 } }, now: { self.clock.withLock { $0 } })
        }
        deinit { try? FileManager.default.removeItem(at: directory) }
    }

    private let roomA = "!a:x.org", roomB = "!b:x.org"
    private let alice = "@alice:x.org", bob = "@bob:x.org", carol = "@carol:x.org", dave = "@dave:x.org"

    private func envelope(_ message: OutgoingInteractive) throws -> InteractiveEnvelope {
        var content: [String: Any] = ["msgtype": "m.text", "body": message.body]
        content[InteractiveCodec.contentKey] = try JSONSerialization.jsonObject(with: message.payload)
        if let root = message.relatesTo { content["m.relates_to"] = ["rel_type": "m.reference", "event_id": root.rawValue] }
        return try #require(InteractiveCodec.decode(type: "m.room.message", content: content))
    }

    private func entry(_ id: String, sender: String, room: String, at: Double, envelope: InteractiveEnvelope?) throws -> SearchIndexEntry {
        SearchIndexEntry(
            room: try RoomID(room), event: try EventID(id), sender: try UserID(sender), senderName: nil, threadRoot: nil, timestamp: Date(timeIntervalSince1970: at),
            content: SearchableContent(kind: .message, body: "card \(id)"), interactive: envelope)
    }

    private func root(_ id: String, issuer: String? = nil, recipient: String? = nil, room: String? = nil, at: Double = 1000, title: String = "Breakfast in bed") throws -> SearchIndexEntry {
        let card = CardModule.Root(
            cardID: "6f1c2a9e-3b0d-4c55-9f0e-1d2b7a8c4e11", template: "custom", category: .gift, title: title, description: nil, art: .init(template: "sunrise"),
            recipient: try UserID(recipient ?? bob), expiresAt: nil)
        return try entry(id, sender: issuer ?? alice, room: room ?? roomA, at: at, envelope: try envelope(try CardModule.outgoingRoot(card, recipientName: "Bob")))
    }

    private func step(_ id: String, _ op: CardModule.Op, on root: String, by sender: String? = nil, room: String? = nil, at: Double) throws -> SearchIndexEntry {
        let from = sender ?? bob
        let message = try CardModule.outgoingOperation(
            op, title: "Breakfast in bed", note: "n", counterpart: try UserID(from == alice ? bob : alice), rootEvent: try EventID(root), opID: "op-\(id)")
        return try entry(id, sender: from, room: room ?? roomA, at: at, envelope: try envelope(message))
    }

    private func live(_ entries: SearchIndexEntry...) -> [SearchIndexOperation] { [.live(entries.map { .message($0) })] }

    private func card(_ store: SearchIndexStore, _ id: String, room: String? = nil) async throws -> IndexedCardEvents? {
        try await store.card(room: try RoomID(room ?? roomA), root: try EventID(id))
    }

    @Test("lists and their silent updates are read back for the collection, never as cards; a deleted update goes")
    func listsAndTheirUpdates() async throws {
        let stage = try Stage(), store = stage.store()
        let list = ListModule.Root(title: "Trip", mode: .todo, items: [.init(id: "aaaaaa", text: "Tickets")])
        let listRoot = try entry("$list", sender: alice, room: roomA, at: 10, envelope: try envelope(try ListModule.outgoingRoot(list)))
        struct Check: Encodable { let item: String; let checked: Bool }
        let tick = try ListModule.outgoingOperation(.check, data: Check(item: "aaaaaa", checked: true), root: try EventID("$list"), opID: "o1")
        let content: [String: Any] = [
            InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: tick.payload),
            "m.relates_to": ["rel_type": "m.reference", "event_id": "$list"],
        ]
        let step = SearchInteractiveStep(
            room: try RoomID(roomA), event: try EventID("$tick"), sender: try UserID(bob), timestamp: Date(timeIntervalSince1970: 11),
            envelope: try #require(InteractiveCodec.decode(type: InteractiveCodec.updateEventType, content: content)))
        try await store.apply([.live([.message(listRoot), .step(step)])])

        let found = try await store.listsAndLedgers(limit: 10)
        #expect(found.map(\.root.eventID.rawValue) == ["$list"])
        #expect(found.first?.operations.map(\.eventID.rawValue) == ["$tick"])
        #expect(try await store.cards(involving: try UserID(alice), after: nil, limit: 10).isEmpty)

        try await store.apply([.live([.removed(try RoomID(roomA), try EventID("$tick"))])])
        #expect(try await store.listsAndLedgers(limit: 10).first?.operations.isEmpty == true)
    }

    @Test("live entries write card rows: the root with its parties, steps with their root, at the event's real time")
    func liveWrites() async throws {
        let stage = try Stage(), store = stage.store()
        let futureRoot = try root("$c", at: 9_000_000_000)  // far after the store's clock: search clamps its own order, cards must not
        try await store.apply(live(futureRoot, try step("$s1", .accept, on: "$c", at: 9_000_000_100), try step("$s2", .redeem, on: "$c", at: 9_000_000_200)))
        let found = try #require(try await card(store, "$c"))
        #expect(found.room.rawValue == roomA && found.root.eventID.rawValue == "$c" && found.root.sender.rawValue == alice)
        #expect(found.root.timestamp == 9_000_000_000_000 && found.root.envelope == futureRoot.interactive && !found.root.isRedacted)
        #expect(found.operations.map(\.eventID.rawValue) == ["$s1", "$s2"] && found.operations.map(\.timestamp) == [9_000_000_100_000, 9_000_000_200_000])
        #expect(found.operations[0].envelope.op == "accept" && found.operations[0].envelope.relatesTo?.rawValue == "$c" && found.operations[0].sender.rawValue == bob)
        let reduced = try #require(found.card)
        #expect(reduced.state.phase == .redeemed && reduced.state.history.map(\.op) == [.accept, .redeem])
        // The same event again changes nothing; a plain message leaves no card row.
        try await store.apply(live(futureRoot))
        try await store.apply(live(try entry("$plain", sender: alice, room: roomA, at: 5, envelope: nil)))
        #expect(try await card(store, "$c")?.operations.count == 2)
        #expect(try await card(store, "$plain") == nil)
        #expect(try await store.statistics().messages == 4)
    }

    @Test("a root that isn't a valid card isn't kept; other rooms don't mix")
    func validity() async throws {
        let stage = try Stage(), store = stage.store()
        try await store.apply(live(try root("$self", issuer: alice, recipient: alice), try root("$ok"), try root("$ok", room: roomB)))
        #expect(try await card(store, "$self") == nil)
        let inA = try await card(store, "$ok"), inB = try await card(store, "$ok", room: roomB)
        #expect(inA != nil && inB != nil)
        try await store.apply(live(try step("$s", .accept, on: "$ok", room: roomB, at: 1100)))
        #expect(try await card(store, "$ok")?.operations.isEmpty == true, "a step belongs to the room it was sent in")
        #expect(try await card(store, "$ok", room: roomB)?.operations.count == 1)
    }

    @Test("history slices write card rows, and an event the slice calls empty takes its row with it")
    func sliceWrites() async throws {
        let stage = try Stage(), store = stage.store()
        let a = try RoomID(roomA)
        let slice = SearchHistorySlice(entries: [try root("$c", at: 10), try step("$s", .accept, on: "$c", at: 20)], oldest: try EventID("$c"), oldestTime: Date(timeIntervalSince1970: 10))
        try await store.apply([.slice(slice, .history(a))])
        #expect(try await card(store, "$c")?.operations.map(\.eventID.rawValue) == ["$s"])
        try await store.apply([.slice(SearchHistorySlice(other: [try EventID("$s")], oldest: try EventID("$c")), .history(a))])
        #expect(try await card(store, "$c")?.operations.isEmpty == true)
    }

    @Test("deletion: a redaction, a recheck that says gone, a left room, and clearing all remove the card rows")
    func removal() async throws {
        let stage = try Stage(), store = stage.store()
        let a = try RoomID(roomA), b = try RoomID(roomB), me = try UserID(alice)
        try await store.apply(live(
            try root("$c"), try step("$s1", .accept, on: "$c", at: 1100), try step("$s2", .redeem, on: "$c", at: 1200), try step("$s3", .fulfill, on: "$c", by: alice, at: 1300),
            try root("$d", at: 2000), try root("$x", room: roomB)))
        try await store.apply([.live([.removed(a, try EventID("$s1"))])])
        #expect(try await card(store, "$c")?.operations.map(\.eventID.rawValue) == ["$s2", "$s3"])
        try await store.record([(a, try EventID("$s2"), .gone), (a, try EventID("$s3"), .unchanged)])
        #expect(try await card(store, "$c")?.operations.map(\.eventID.rawValue) == ["$s3"])
        try await store.apply([.live([.removed(a, try EventID("$d"))])])
        #expect(try await card(store, "$d") == nil)
        #expect(try await store.cards(involving: me, after: nil, limit: 10).map(\.root.eventID.rawValue) == ["$x", "$c"], "equal times: by event ID")
        try await store.apply([.removeRooms([b])])
        #expect(try await card(store, "$x", room: roomB) == nil)
        #expect(try await store.cards(involving: me, after: nil, limit: 10).map(\.root.eventID.rawValue) == ["$c"])
        try await store.clear()
        #expect(try await store.cards(involving: me, after: nil, limit: 10).isEmpty)
        #expect(try await card(store, "$c") == nil)
    }

    @Test("cards(involving:) returns what the person gave and received, newest first, with their steps, a page at a time")
    func byParty() async throws {
        let stage = try Stage(), store = stage.store()
        try await store.apply(live(
            try root("$g1", issuer: alice, recipient: bob, at: 100), try root("$g2", issuer: alice, recipient: carol, at: 300),
            try root("$r1", issuer: carol, recipient: alice, room: roomB, at: 200), try root("$r2", issuer: dave, recipient: alice, at: 400),
            try root("$o", issuer: carol, recipient: dave, at: 500), try step("$s", .accept, on: "$g1", at: 150), try step("$t", .accept, on: "$o", by: dave, at: 600)))
        let me = try UserID(alice)
        let all = try await store.cards(involving: me, after: nil, limit: 10)
        #expect(all.map(\.root.eventID.rawValue) == ["$r2", "$g2", "$r1", "$g1"])
        #expect(all.map(\.room.rawValue) == [roomA, roomA, roomB, roomA])
        #expect(all[3].operations.map(\.eventID.rawValue) == ["$s"] && all[0].operations.isEmpty)
        #expect(all[3].card?.state.phase == .accepted)
        #expect(try await store.cards(involving: try UserID(bob), after: nil, limit: 10).map(\.root.eventID.rawValue) == ["$g1"])
        #expect(try await store.cards(involving: try UserID(dave), after: nil, limit: 10).map(\.root.eventID.rawValue) == ["$o", "$r2"])
        var seen: [String] = [], cursor: CardIndexCursor?
        repeat {
            let page = try await store.cards(involving: me, after: cursor, limit: 3)
            seen += page.map(\.root.eventID.rawValue)
            cursor = page.count == 3 ? page.last?.cursor : nil
        } while cursor != nil
        #expect(seen == ["$r2", "$g2", "$r1", "$g1"])
        #expect(try await store.cards(involving: me, after: nil, limit: 0).isEmpty)
        // Equal times are ordered by event ID, and a cursor splits them without losing or repeating any.
        try await store.apply(live(try root("$e1", at: 700), try root("$e2", at: 700), try root("$e3", at: 700)))
        let first = try await store.cards(involving: me, after: nil, limit: 2)
        let second = try await store.cards(involving: me, after: first.last?.cursor, limit: 2)
        #expect(first.map(\.root.eventID.rawValue) == ["$e3", "$e2"] && second.map(\.root.eventID.rawValue) == ["$e1", "$r2"])
    }

    @Test("many cards at once read their steps in one pass")
    func manyCards() async throws {
        let stage = try Stage(), store = stage.store()
        var entries: [SearchIndexEntry] = []
        for number in 0..<450 {
            entries.append(try root("$c\(number)", at: Double(1000 + number)))
            entries.append(try step("$s\(number)", .accept, on: "$c\(number)", at: Double(1000 + number) + 0.5))
        }
        try await store.apply([.live(entries.map { .message($0) })])
        let all = try await store.cards(involving: try UserID(alice), after: nil, limit: 450)
        #expect(all.count == 450 && all.allSatisfy { $0.operations.count == 1 && $0.operations[0].eventID.rawValue == "$s" + $0.root.eventID.rawValue.dropFirst(2) })
    }

    @Test("while the file can't be opened the card reads throw .storage(.unavailable); what arrives meanwhile is kept and appears after")
    func locked() async throws {
        let stage = try Stage(), store = stage.store()
        try await store.apply(live(try root("$c")))
        await store.suspend(rooms: [])
        stage.readable.withLock { $0 = false }
        await #expect(throws: HaloError.storage(.unavailable)) { _ = try await store.cards(involving: try UserID(alice), after: nil, limit: 5) }
        await #expect(throws: HaloError.storage(.unavailable)) { _ = try await store.card(room: try RoomID(roomA), root: try EventID("$c")) }
        try await store.apply(live(try step("$s", .accept, on: "$c", at: 1100)))
        stage.readable.withLock { $0 = true }
        await store.resume()
        #expect(try await card(store, "$c")?.operations.map(\.eventID.rawValue) == ["$s"], "held in the encrypted file with its envelope")
    }

    @Test("a file of schema 2 is replaced by an empty one with the card table")
    func schemaTwo() async throws {
        let stage = try Stage()
        var store = stage.store()
        try await store.apply(live(try root("$c")))
        await store.suspend(rooms: [])
        let path = stage.directory.appendingPathComponent("search-index.sqlite")
        do {
            let queue = try DatabaseQueue(path: path.path)
            try await queue.write { db in
                try db.execute(sql: "DROP TABLE card_event")
                try db.execute(sql: "PRAGMA user_version = 2")
            }
            try queue.close()
        }
        store = stage.store()
        #expect(try await card(store, "$c") == nil)
        #expect(try await store.statistics().messages == 0)
        try await store.apply(live(try root("$c")))
        #expect(try await card(store, "$c") != nil)
        #expect(SearchIndexStore.schemaVersion == 8)  // schema 8 says of each card row where it came from
    }

    private func from(_ origin: EventOrigin, _ entry: SearchIndexEntry) -> SearchIndexEntry {
        SearchIndexEntry(room: entry.room, event: entry.event, sender: entry.sender, senderName: nil, threadRoot: nil, timestamp: entry.timestamp,
                         content: entry.content, interactive: entry.interactive, origin: origin)
    }

    @Test("A doubtful copy never replaces a row that counts, and a better one replaces it; the origin survives reopening")
    func origins() async throws {
        let stage = try Stage(), store = stage.store()
        try await store.apply(live(from(.unproven, try root("$c")), from(.clear, try step("$s", .accept, on: "$c", at: 1100))))
        let doubtful = try #require(try await card(stage.store(), "$c"))
        #expect(doubtful.root.origin == .unproven && doubtful.operations.map(\.origin) == [.clear] && doubtful.card == nil)
        try await store.apply(live(try root("$c"), from(.unproven, try root("$c", title: "Something else"))))
        let real = try #require(try await card(stage.store(), "$c"))
        #expect(real.root.origin == .proven && real.card?.state.phase == .accepted && real.card?.state.root.title == "Breakfast in bed")
    }

    @Test("A doubtful card event is asked about again, later each time, until its sender is proven")
    func readsDoubtfulAgain() async throws {
        let stage = try Stage(), store = stage.store()
        let a = try RoomID(roomA)
        try await store.apply([.slice(SearchHistorySlice(reachedStart: true), .history(a))])
        try await store.apply(live(from(.unproven, try root("$c")), try step("$s", .accept, on: "$c", at: 1100)))
        #expect(try await store.statistics().undecryptable == 0, "it can be read, only not trusted")
        stage.clock.withLock { $0 += 7 * 86_400 }
        #expect(try await store.nextWork(rooms: [a], limit: 5) == [.retry(a, around: try EventID("$c"))])
        try await store.apply(live(from(.unproven, try root("$c"))))
        #expect(try await store.nextWork(rooms: [a], limit: 5).isEmpty)
        try await store.retryUndecryptableNow()
        #expect(try await store.nextWork(rooms: [a], limit: 5) == [.retry(a, around: try EventID("$c"))])
        try await store.apply(live(try root("$c")))
        stage.clock.withLock { $0 += 60 * 86_400 }
        #expect(try await store.nextWork(rooms: [a], limit: 5).isEmpty)
    }

    @Test("Upgrading from schema 7 reads the rooms with card events again; the messages stay")
    func upgrade() async throws {
        let stage = try Stage()
        var store = stage.store()
        let a = try RoomID(roomA), b = try RoomID(roomB)
        try await store.apply([.slice(SearchHistorySlice(entries: [try root("$c")], reachedStart: true), .history(a)),
                               .slice(SearchHistorySlice(entries: [try entry("$m", sender: alice, room: roomB, at: 5, envelope: nil)], reachedStart: true), .history(b))])
        await store.suspend(rooms: [])
        do {
            let queue = try DatabaseQueue(path: stage.directory.appendingPathComponent("search-index.sqlite").path)
            try await queue.write { db in
                try db.execute(sql: "ALTER TABLE card_event DROP COLUMN origin")
                try db.execute(sql: "PRAGMA user_version = 7")
            }
            try queue.close()
        }
        store = stage.store()
        #expect(try await card(store, "$c") == nil)
        #expect(try await store.statistics().messages == 2)
        #expect(try await store.nextWork(rooms: [a, b], limit: 5) == [.start(a)])
        try await store.apply(live(try root("$c")))
        #expect(try await card(store, "$c")?.card != nil)
    }

    @Test("A card an older version held while the phone was locked is found as a message, and its room read again")
    func heldByOlderVersion() async throws {
        let stage = try Stage()
        let a = try RoomID(roomA)
        let holding = SearchHoldingFile(directory: stage.directory, cipher: stage.cipher)
        try holding.append([.slice(SearchHistorySlice(entries: [try root("$c")], reachedStart: true), .history(a)), .live([.message(try step("$s", .accept, on: "$c", at: 1100))])])
        try FileManager.default.moveItem(at: stage.directory.appendingPathComponent("search-holding-8"), to: stage.directory.appendingPathComponent("search-holding-7"))
        let store = stage.store()
        #expect(try await card(store, "$c") == nil)
        #expect(try await store.statistics().messages == 2)
        #expect(try await store.nextWork(rooms: [a], limit: 5) == [.start(a)])
    }

    @Test("a chat's dashboard reads only that chat: its lists, and the cards its reader is part of")
    func oneRoom() async throws {
        let stage = try Stage(), store = stage.store()
        func list(_ id: String, room: String, at: Double) throws -> SearchIndexEntry {
            let root = ListModule.Root(title: id, mode: .todo, items: [.init(id: "aaaaaa", text: "Tickets")])
            return try entry(id, sender: alice, room: room, at: at, envelope: try envelope(try ListModule.outgoingRoot(root)))
        }
        try await store.apply(live(
            try list("$listA", room: roomA, at: 1), try list("$listB", room: roomB, at: 2),
            try root("$cardA", room: roomA, at: 3), try root("$cardB", room: roomB, at: 4), try root("$others", issuer: carol, recipient: dave, room: roomA, at: 5),
            try root("$older", room: roomA, at: 0)))
        let room = try RoomID(roomA), reader = try UserID(bob)

        #expect(try await store.listsAndLedgers(in: room, limit: 10).map(\.root.eventID.rawValue) == ["$listA"])
        #expect(try await store.listsAndLedgers(limit: 10).count == 2)
        let first = try await store.cards(involving: reader, in: room, after: nil, limit: 1)
        #expect(first.map(\.root.eventID.rawValue) == ["$cardA"])
        #expect(try await store.cards(involving: reader, in: room, after: first.first?.cursor, limit: 10).map(\.root.eventID.rawValue) == ["$older"])
        #expect(try await store.cards(involving: reader, after: nil, limit: 10).count == 3)
    }
}
