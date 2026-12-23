import Foundation
import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("Lists & Expenses collection")
struct ListCollectionTests {
    private let room: RoomID
    private let alice: UserID

    init() throws {
        room = try RoomID("!r:x.org")
        alice = try UserID("@a:x.org")
    }

    private func event(_ id: String, at time: Int64, _ message: OutgoingInteractive) throws -> InteractiveEvent {
        var content: [String: Any] = [InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: message.payload)]
        if let root = message.relatesTo { content["m.relates_to"] = ["rel_type": "m.reference", "event_id": root.rawValue] }
        let type = message.role == .update ? InteractiveCodec.updateEventType : "m.room.message"
        if type == "m.room.message" { content["msgtype"] = "m.text"; content["body"] = message.body }
        let envelope = try #require(InteractiveCodec.decode(type: type, content: content))
        return InteractiveEvent(eventID: try EventID("$" + id), sender: alice, timestamp: time, envelope: envelope)
    }

    @Test("an entry carries its operations, the most recently changed comes first, and other kinds are left out")
    func entries() throws {
        let list = ListModule.Root(title: "Trip", mode: .todo, items: [.init(id: "aaaaaa", text: "Tickets")])
        let listRoot = try event("list", at: 1, try ListModule.outgoingRoot(list))
        let ledgerRoot = try event("ledger", at: 2, try LedgerModule.outgoingRoot(.init(title: "Flat", currency: "EUR")))
        struct Check: Encodable { let item: String; let checked: Bool }
        let tick = try event("tick", at: 3, try ListModule.outgoingOperation(.check, data: Check(item: "aaaaaa", checked: true),
                                                                             root: listRoot.eventID, opID: "o1"))
        let dice = try event("dice", at: 4, try DiceModule.outgoing(.init(sides: 6, values: [3])))
        let found = [
            IndexedCardEvents(room: room, root: ledgerRoot, operations: []),
            IndexedCardEvents(room: room, root: listRoot, operations: [tick]),
            IndexedCardEvents(room: room, root: dice, operations: []),
        ]

        let entries = ListCollection.entries(found)

        #expect(entries.map(\.id) == [listRoot.eventID, ledgerRoot.eventID])
        #expect(entries.first?.lastActivity == 3)
        #expect(entries.first?.steps == [tick.eventID])
        guard case .list(let state) = entries.first?.object else { Issue.record("not a list"); return }
        #expect(state.items.map(\.isChecked) == [true])
    }
}
