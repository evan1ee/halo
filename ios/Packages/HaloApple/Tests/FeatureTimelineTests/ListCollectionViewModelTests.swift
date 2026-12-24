import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@MainActor
@Suite("To-dos and Expenses screens")
struct ListCollectionViewModelTests {
    private let room: RoomID
    private let me: UserID
    private let index = FakeCardIndex()
    private let sender = FakeInteractiveSendPort()

    init() throws {
        room = try RoomID("!r:x.org")
        me = try UserID("@a:x.org")
    }

    private func root(_ id: String, at time: Int64, _ message: OutgoingInteractive) throws -> InteractiveEvent {
        let content: [String: Any] = [InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: message.payload),
                                      "msgtype": "m.text", "body": message.body]
        let envelope = try #require(InteractiveCodec.decode(type: "m.room.message", content: content))
        return InteractiveEvent(eventID: try EventID("$" + id), sender: me, timestamp: time, envelope: envelope)
    }

    private func model(_ kind: ListCollectionViewModel.Kind = .todos) -> ListCollectionViewModel {
        ListCollectionViewModel(kind: kind, index: index, sender: sender, repairer: nil, me: me,
                                environment: ListCollectionEnvironment(chatName: { _ in "Flatmates" }))
    }

    @Test("to-dos and expenses each have their own screen, with the chat's name")
    func kinds() async throws {
        let list = ListModule.Root(title: "Trip", mode: .checklist, items: [.init(id: "aaaaaa", text: "Tickets")])
        index.add(try root("list", at: 1, try ListModule.outgoingRoot(list)), in: room)
        index.add(try root("ledger", at: 2, try LedgerModule.outgoingRoot(.init(title: "Flat", currency: "EUR"))), in: room)
        let model = model()

        await model.load()

        #expect(model.content == .loaded)
        #expect(model.visible.map(\.id.rawValue) == ["$list"])
        let expenses = self.model(.expenses)
        await expenses.load()
        #expect(expenses.visible.map(\.id.rawValue) == ["$ledger"])
        #expect(model.chatNames[room] == "Flatmates")
    }

    @Test("a tick from the collection goes to the list's chat and shows as saving")
    func tick() async throws {
        let list = ListModule.Root(title: "Trip", mode: .checklist, items: [.init(id: "aaaaaa", text: "Tickets")])
        index.add(try root("list", at: 1, try ListModule.outgoingRoot(list)), in: room)
        let model = model()
        await model.load()
        let entry = try #require(model.visible.first)
        let host = model.host(for: entry)
        guard case .list(let state) = host.interactiveObject(entry.id) else { Issue.record("no list"); return }

        await host.interactive.check(try #require(state.items.first), checked: true, in: entry.id)

        let sent = try #require(sender.sent(in: room).first)
        #expect(sent.role == .update && sent.relatesTo == entry.id)
        #expect(host.interactive.pending[entry.id]?.count == 1)
        #expect(model.host(for: entry) === host)
    }

    @Test("a to-do with every item ticked leaves the unfinished ones; an empty one stays")
    func finishedApart() async throws {
        let list = ListModule.Root(title: "Trip", mode: .todo, items: [.init(id: "aaaaaa", text: "Tickets")])
        let listRoot = try root("list", at: 1, try ListModule.outgoingRoot(list))
        index.add(listRoot, in: room)
        index.add(try root("empty", at: 2, try ListModule.outgoingRoot(.init(title: "Later", mode: .todo, items: []))), in: room)
        let model = model()
        await model.load()
        #expect(model.unfinished.map(\.id.rawValue) == ["$empty", "$list"])
        #expect(model.finished.isEmpty)

        struct Check: Encodable { let item: String; let checked: Bool }
        let tick = try ListModule.outgoingOperation(.check, data: Check(item: "aaaaaa", checked: true), root: listRoot.eventID, opID: "o1")
        let content: [String: Any] = [InteractiveCodec.contentKey: try JSONSerialization.jsonObject(with: tick.payload),
                                      "m.relates_to": ["rel_type": "m.reference", "event_id": "$list"]]
        let envelope = try #require(InteractiveCodec.decode(type: InteractiveCodec.updateEventType, content: content))
        index.add(InteractiveEvent(eventID: try EventID("$tick"), sender: me, timestamp: 3, envelope: envelope), in: room)
        await model.load()

        #expect(model.unfinished.map(\.id.rawValue) == ["$empty"])
        #expect(model.finished.map(\.id.rawValue) == ["$list"])
    }

    @Test("a ledger says where you stand; a to-do has no standing")
    func standing() async throws {
        index.add(try root("list", at: 1, try ListModule.outgoingRoot(.init(title: "Trip", mode: .todo, items: []))), in: room)
        index.add(try root("ledger", at: 2, try LedgerModule.outgoingRoot(.init(title: "Flat", currency: "EUR"))), in: room)
        let todos = model()
        await todos.load()
        #expect(todos.standing(try #require(todos.visible.first)) == nil)
        let expenses = model(.expenses)
        await expenses.load()
        #expect(expenses.standing(try #require(expenses.visible.first)) == .settled)
        #expect(expenses.name(try UserID("@sam:x.org"), in: room) == "sam")
    }

    @Test("a locked phone reads as locked, not as an error")
    func locked() async {
        index.fail(with: .storage(.unavailable))
        let model = model()
        await model.load()
        #expect(model.content == .locked)
    }
}
