import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// Owns docs/conformance/interactive_v1.json (web: web/src/matrix/__tests__/interactiveConformance.test.ts). Effects have their
/// own files, and polls are counted by the SDK on iOS.
@Suite("Interactive message conformance vectors (shared with Halo Web)")
struct InteractiveConformanceTests {
    typealias Object = [String: Any]

    @Test("The committed messages are what these modules give")
    func vectors() throws {
        let cases = Self.envelopes() + Self.lists() + Self.ledgers() + Self.wheels() + Self.cards() + Self.origins() + Self.others()
        try ConformanceFile.check("interactive_v1.json", cases.map { name, events in
            ["name": name, "events": events.map(\.json), "expected": Self.expected(events)]
        })
    }

    // MARK: Events

    static let ann = "@ann:x.org", bob = "@bob:x.org", carol = "@carol:y.org", eve = "@eve:x.org"
    static let message = "m.room.message", update = InteractiveCodec.updateEventType

    struct Event {
        var id: String
        var sender: String
        var timestamp: Int64
        var type: String
        var content: Object
        var redacted = false
        /// Absent means proven.
        var origin = EventOrigin.proven

        var json: Object {
            var json: Object = ["eventID": id, "sender": sender, "timestamp": timestamp, "type": type, "content": content]
            if redacted { json["redacted"] = true }
            if origin != .proven { json["origin"] = origin.rawValue }
            return json
        }
    }

    static func root(_ kind: String, _ data: Any, id: String = "$root", by sender: String = ann, at timestamp: Int64 = 1_000,
                     fields: Object = [:], msgtype: String = "m.text") -> Event {
        let object: Object = ["kind": kind, "v": 1, "data": data]
        return Event(id: id, sender: sender, timestamp: timestamp, type: message,
                     content: ["msgtype": msgtype, "body": "fallback", InteractiveCodec.contentKey: object.merging(fields) { $1 }])
    }

    enum Transport { case silent, notice, text }

    /// The operation's ID also names its event and its `op_id`.
    static func op(_ kind: String, _ op: String, _ data: Any = Object(), _ id: String, by sender: String = ann, at timestamp: Int64,
                   as transport: Transport = .silent, opID: Any? = nil, fields: Object = [:]) -> Event {
        let object: Object = ["kind": kind, "v": 1, "op": op, "op_id": opID ?? id, "data": data]
        var content: Object = [
            "m.relates_to": ["rel_type": "m.reference", "event_id": "$root"], InteractiveCodec.contentKey: object.merging(fields) { $1 },
        ]
        if transport != .silent { content["msgtype"] = transport == .notice ? "m.notice" : "m.text"; content["body"] = "fallback" }
        return Event(id: "$" + id, sender: sender, timestamp: timestamp, type: transport == .silent ? update : message, content: content)
    }

    static func redacted(_ event: Event) -> Event { var event = event; event.redacted = true; return event }

    static func from(_ origin: EventOrigin, _ event: Event) -> Event { var event = event; event.origin = origin; return event }

    static func related(_ event: Event, _ relation: Object) -> Event {
        var event = event
        event.content["m.relates_to"] = relation
        return event
    }

    // MARK: Cases

    static let list = "organize.list", ledger = "manage.ledger", wheel = "play.wheel", card = "give.card"
    static let family = "👩‍👩‍👧"

    static func listRoot(_ change: Object = [:]) -> Event {
        let data: Object = ["title": "Groceries", "mode": "checklist", "items": [["id": "milk", "text": "Milk"], ["id": "eggs", "text": "Eggs"]]]
        return root(list, data.merging(change) { $1 })
    }

    static func check(_ id: String, by sender: String = bob, at timestamp: Int64, checked: Any = true, item: String = "milk") -> Event {
        op(list, "item.check", ["item": item, "checked": checked] as Object, id, by: sender, at: timestamp)
    }

    static func envelopes() -> [(String, [Event])] {
        let add: Object = ["item": ["id": "tea", "text": "Tea"]]
        return [
            ("a message without operations", [listRoot()]),
            ("fields nobody knows are ignored", [root(list, ["title": "T", "mode": "todo", "items": [Any](), "later": 1] as Object, fields: ["extra": true])]),
            ("a notice can be a root", [root("play.dice", ["sides": 6, "values": [1]] as Object, msgtype: "m.notice")]),
            ("a picture cannot be a root", [root("play.dice", ["sides": 6, "values": [1]] as Object, msgtype: "m.image")]),
            ("a root never carries an operation", [root("play.dice", ["sides": 6, "values": [1]] as Object, fields: ["op": "x"])]),
            ("an operation name that is no text", [root("play.dice", ["sides": 6, "values": [1]] as Object, fields: ["op": 5])]),
            ("an op_id that is no text", [root("play.dice", ["sides": 6, "values": [1]] as Object, fields: ["op_id": 5])]),
            ("an empty operation name is null", [root("play.dice", ["sides": 6, "values": [1]] as Object, fields: ["op": NSNull()])]),
            ("a version that is text", [root("play.dice", ["sides": 6, "values": [1]] as Object, fields: ["v": "1"])]),
            ("a newer version", [root("play.dice", ["sides": 6, "values": [1]] as Object, fields: ["v": 2])]),
            ("an unknown kind", [root("play.chess", Object())]),
            ("a kind in capitals", [root("Play.Dice", ["sides": 6, "values": [1]] as Object)]),
            ("data that is a list", [root("play.dice", [6, 1])]),
            ("an edit is never a root", [related(listRoot(), ["rel_type": "m.replace", "event_id": "$other"])]),
            ("a reply can be a root", [related(listRoot(), ["m.in_reply_to": ["event_id": "$other"]])]),
            ("a reference to something that is no event", [related(listRoot(), ["rel_type": "m.reference", "event_id": "other"])]),
            ("a deleted root", [redacted(listRoot()), check("c1", at: 2_000)]),
            ("a deleted operation", [listRoot(), redacted(check("c1", at: 2_000))]),
            ("operations in a notice and in a text", [listRoot(), op(list, "item.add", add, "a1", at: 2_000, as: .notice),
                                                      op(list, "item.check", ["item": "tea", "checked": true] as Object, "c1", at: 3_000, as: .text)]),
            ("operations of another kind, version or root", [
                listRoot(), op(ledger, "item.check", ["item": "milk", "checked": true] as Object, "k", at: 2_000),
                op(list, "item.check", ["item": "milk", "checked": true] as Object, "v", at: 2_100, fields: ["v": 2]),
                related(check("r", at: 2_200), ["rel_type": "m.reference", "event_id": "$other"]),
                related(check("t", at: 2_300), ["rel_type": "m.thread", "event_id": "$root"]),
            ]),
            ("operations without an op_id", [listRoot(), op(list, "item.check", ["item": "milk", "checked": true] as Object, "c1", at: 2_000, opID: "")]),
            ("the first of an op_id counts, in any arrival order", [
                listRoot(), op(list, "item.edit", ["item": "milk", "text": "Second"], "e2", at: 3_000, opID: "same"),
                op(list, "item.edit", ["item": "milk", "text": "First"], "e1", at: 2_000, opID: "same"),
            ]),
            ("the same time goes by event ID", [
                listRoot(), op(list, "item.edit", ["item": "milk", "text": "From b"], "b", at: 2_000), op(list, "item.edit", ["item": "milk", "text": "From B"], "B", at: 2_000),
            ]),
            ("op_ids are counted in characters", [
                listRoot(), op(list, "item.add", add, "a1", at: 2_000, opID: String(repeating: family, count: 64)),
                op(list, "item.check", ["item": "milk", "checked": true] as Object, "c1", at: 3_000, opID: String(repeating: "x", count: 65)),
            ]),
        ]
    }

    static func lists() -> [(String, [Event])] {
        func text(_ text: String) -> Object { ["items": [["id": "milk", "text": text]]] }
        func item(_ change: Object) -> Object { ["items": [(["id": "milk", "text": "Milk"] as Object).merging(change) { $1 }]] }
        return [
            ("list: add, check, edit, remove and uncheck", [
                listRoot(), op(list, "item.add", ["item": ["id": "tea", "text": "Tea"]], "a", by: bob, at: 2_000), check("c", at: 2_100), check("d", at: 2_200, item: "eggs"),
                op(list, "item.edit", ["item": "tea", "text": "Green tea"], "e", by: bob, at: 2_300), check("f", at: 2_400, checked: false),
                op(list, "item.remove", ["item": "eggs"], "g", at: 2_500), op(list, "item.add", ["item": ["id": "eggs", "text": "Again"]], "h", at: 2_600),
            ]),
            ("list: only the creators change or remove", [
                listRoot(), op(list, "item.edit", ["item": "milk", "text": "Beer"], "a", by: bob, at: 2_000),
                op(list, "item.remove", ["item": "milk"], "b", by: bob, at: 2_100), op(list, "item.due", ["item": "milk", "due": "2027-01-02"], "c", by: bob, at: 2_200),
                op(list, "list.close", Object(), "d", by: bob, at: 2_300), op(list, "item.due", ["item": "eggs", "due": "2027-01-02"], "e", at: 2_400),
            ]),
            ("list: assigning", [
                listRoot(["mode": "todo"]), op(list, "item.assign", ["item": "milk", "assignee": carol], "a", by: bob, at: 2_000),
                op(list, "item.assign", ["item": "milk", "assignee": bob], "b", by: bob, at: 2_100), op(list, "item.assign", ["item": "eggs", "assignee": carol], "c", at: 2_200),
                op(list, "item.assign", ["item": "eggs"], "d", by: bob, at: 2_300), op(list, "item.assign", ["item": "milk", "assignee": NSNull()] as Object, "e", by: bob, at: 2_400),
                op(list, "item.assign", ["item": "eggs", "assignee": "carol"], "f", at: 2_500),
            ]),
            ("list: closed and reopened", [
                listRoot(), op(list, "list.close", Object(), "a", at: 2_000), check("b", at: 2_100), op(list, "list.reopen", Object(), "c", at: 2_200), check("d", at: 2_300, item: "eggs"),
            ]),
            ("list: operations with the wrong types", [
                listRoot(), check("a", at: 2_000, checked: "yes"), op(list, "item.check", ["item": 5, "checked": true] as Object, "b", at: 2_100),
                op(list, "item.add", ["item": "tea"], "c", at: 2_200), op(list, "item.add", Object(), "d", at: 2_300), op(list, "item.edit", ["item": "milk", "text": "  "], "e", at: 2_400),
                op(list, "item.due", ["item": "milk", "due": "tomorrow"], "f", at: 2_500), op(list, "item.later", ["item": "milk"], "g", at: 2_600),
            ]),
            ("list: spaces are kept", [listRoot(["title": " Groceries "].merging(text(" Milk ")) { $1 }), op(list, "item.edit", ["item": "milk", "text": " Oat milk "], "a", at: 2_000)]),
            ("list: 200 family emoji fit", [listRoot(text(String(repeating: family, count: 200)))]),
            ("list: 201 characters do not", [listRoot(text(String(repeating: "a", count: 201)))]),
            ("list: a blank title", [listRoot(["title": " \n"])]),
            ("list: an unknown mode", [listRoot(["mode": "kanban"])]),
            ("list: an item ID used twice", [listRoot(["items": [["id": "milk", "text": "A"], ["id": "milk", "text": "B"]]])]),
            ("list: an item ID in capitals", [listRoot(item(["id": "Milk"]))]),
            ("list: an assignee who is no user", [listRoot(item(["assignee": "bob"]))]),
            ("list: an assignee with a space", [listRoot(item(["assignee": "@bo b:x.org"]))]),
            ("list: a due date and an assignee", [listRoot(item(["assignee": bob, "due": "2027-02-28"]))]),
            ("list: null is the same as nothing", [listRoot(item(["assignee": NSNull(), "due": NSNull()]))]),
            ("list: a month that doesn't exist", [listRoot(item(["due": "2027-13-01"]))]),
            ("list: a date with a gap", [listRoot(item(["due": "2027--01-01"]))]),
            ("list: a date with a sign", [listRoot(item(["due": "2027-+1-01"]))]),
        ]
    }

    static func expense(_ id: String, _ amount: Any, payer: String = ann, split: Any, by sender: String = ann, at timestamp: Int64,
                        description: String = "Dinner") -> Event {
        op(ledger, "expense.add", ["expense": ["id": id, "payer": payer, "amount_minor": amount, "description": description, "split": split] as Object],
           "e\(timestamp)", by: sender, at: timestamp)
    }

    static func settle(_ id: String, _ amount: Any, from: String, to: String, by sender: String, at timestamp: Int64) -> Event {
        op(ledger, "settle.add", ["settlement": ["id": id, "from": from, "to": to, "amount_minor": amount] as Object], "s\(timestamp)", by: sender, at: timestamp)
    }

    static func equal(_ between: Any) -> Object { ["type": "equal", "between": between] }

    static func ledgers() -> [(String, [Event])] {
        let start = root(ledger, ["title": "Trip", "currency": "EUR"])
        let all = equal([carol, bob, ann]), good = expense("ok", 90, split: all, at: 9_000)
        func void(_ op: String, _ data: Any, by sender: String = ann, at timestamp: Int64) -> Event { self.op(ledger, op, data, "v\(timestamp)", by: sender, at: timestamp) }
        return [
            ("ledger: the remainder goes by user ID", [start, expense("a1", 100, split: all, at: 2_000)]),
            ("ledger: exact amounts, a settlement and who pays whom", [
                start, expense("a1", 1_000, split: ["type": "amounts", "shares": [ann: 100, bob: 700, carol: 200]] as Object, at: 2_000),
                expense("a2", 300, payer: bob, split: equal([bob, carol, eve]), by: bob, at: 2_100), settle("s1", 500, from: bob, to: ann, by: ann, at: 2_200),
            ]),
            ("ledger: voided by the one who added it or the creator", [
                start, expense("a1", 90, split: all, by: bob, at: 2_000), expense("a2", 60, split: all, by: bob, at: 2_100), expense("a3", 30, split: all, by: bob, at: 2_200),
                void("expense.void", ["expense": "a1"], by: bob, at: 3_000), void("expense.void", ["expense": "a2"], at: 3_100),
                void("expense.void", ["expense": "a3"], by: carol, at: 3_200), void("expense.void", ["expense": "a1"], at: 3_300),
            ]),
            ("ledger: a settlement is voided", [
                start, good, settle("s1", 30, from: bob, to: ann, by: bob, at: 9_100), void("settle.void", ["settlement": "s1"], by: bob, at: 9_200),
            ]),
            ("ledger: a void names its entry under either key", [
                start, good, settle("s1", 30, from: bob, to: ann, by: bob, at: 9_100), void("expense.void", ["settlement": "ok"], at: 9_200),
                void("settle.void", ["expense": "s1"], by: bob, at: 9_300),
            ]),
            ("ledger: an expense and a settlement can share an ID", [start, good, settle("ok", 30, from: bob, to: ann, by: bob, at: 9_100)]),
            ("ledger: an ID is used once, even after a void", [
                start, expense("a1", 90, split: all, at: 2_000), void("expense.void", ["expense": "a1"], at: 2_100), expense("a1", 60, split: all, at: 2_200),
            ]),
            ("ledger: only the two people record a settlement", [start, good, settle("s1", 30, from: bob, to: ann, by: carol, at: 9_100)]),
            ("ledger: settling with oneself", [start, good, settle("s1", 30, from: bob, to: bob, by: bob, at: 9_100)]),
            ("ledger: splits that are incomplete", [
                start, expense("a1", 90, split: ["type": "equal"], at: 2_000), expense("a2", 90, split: ["type": "amounts"], at: 2_100), expense("a3", 90, split: "equal", at: 2_200),
                expense("a4", 90, split: ["type": "half"], at: 2_300), expense("a5", 90, split: NSNull(), at: 2_400), expense("a6", 90, split: Object(), at: 2_500), good,
            ]),
            ("ledger: splits with the wrong members", [
                start, expense("a1", 90, split: equal([Any]()), at: 2_000), expense("a2", 90, split: equal([ann, ann]), at: 2_100), expense("a3", 90, split: equal([ann, 5] as [Any]), at: 2_200),
                expense("a4", 90, split: equal([ann, "bob"]), at: 2_300), expense("a5", 90, split: equal(ann), at: 2_400), expense("a6", 90, split: equal([ann, NSNull()] as [Any]), at: 2_500), good,
            ]),
            ("ledger: shares that don't add up", [
                start, expense("a1", 90, split: ["type": "amounts", "shares": [ann: 80]] as Object, at: 2_000),
                expense("a2", 90, split: ["type": "amounts", "shares": [ann: 100, bob: -10]] as Object, at: 2_100),
                expense("a3", 90, split: ["type": "amounts", "shares": [ann: "90"]] as Object, at: 2_200), expense("a4", 90, split: ["type": "amounts", "shares": Object()] as Object, at: 2_300), good,
            ]),
            ("ledger: amounts out of range", [
                start, expense("a1", 0, split: all, at: 2_000), expense("a2", -5, split: all, at: 2_100), expense("a3", 1.5, split: all, at: 2_200),
                expense("a4", 1_000_000_000_001, split: all, at: 2_300), expense("a5", "90", split: all, at: 2_400), expense("a6", 1_000_000_000_000, split: all, at: 2_500),
                settle("s1", 0, from: bob, to: ann, by: bob, at: 2_600),
            ]),
            ("ledger: descriptions", [
                start, expense("a1", 90, split: all, at: 2_000, description: " Dinner "), expense("a2", 90, split: all, at: 2_100, description: " "),
                expense("a3", 90, split: all, at: 2_200, description: String(repeating: family, count: 200)), expense("a4", 90, split: all, at: 2_300, description: String(repeating: "a", count: 201)),
            ]),
            ("ledger: an entry that is no object", [
                start, op(ledger, "expense.add", ["expense": "a1"], "x1", at: 2_000), op(ledger, "expense.add", ["expense": [1]], "x2", at: 2_100),
                op(ledger, "settle.add", ["settlement": NSNull()], "x3", at: 2_200), op(ledger, "expense.void", Object(), "x4", at: 2_300), good,
            ]),
            ("ledger: a currency in small letters", [root(ledger, ["title": "Trip", "currency": "eur"])]),
        ]
    }

    static func wheels() -> [(String, [Event])] {
        func data(_ change: Object = [:]) -> Object {
            (["title": "Lunch", "items": [["id": "a", "label": "Pizza", "weight": 1], ["id": "b", "label": "Soup", "weight": 3], ["id": "c", "label": "Nothing", "weight": 2, "lose": true]] as [Object],
              "max_plays": 1] as Object).merging(change) { $1 }
        }
        func items(_ change: Object) -> Object { ["items": [["id": "a", "label": "Pizza", "weight": 1] as Object, (["id": "b", "label": "Soup", "weight": 3] as Object).merging(change) { $1 }]] }
        func spin(_ id: String, by sender: String = bob, at timestamp: Int64) -> Event { op(wheel, "wheel.spin", Object(), id, by: sender, at: timestamp) }
        return [
            ("wheel: one spin each", [root(wheel, data()), spin("s1", at: 2_000), spin("s2", at: 2_100), spin("s3", by: carol, at: 2_200)]),
            ("wheel: as often as you like", [root(wheel, data(["max_plays": NSNull()]))] + (0..<12).map { spin("n\($0)", at: 2_000 + Int64($0)) }),
            ("wheel: spaces and a description", [root(wheel, data(["title": " Lunch ", "description": " Who pays? "]).merging(items(["label": " Soup "])) { $1 })]),
            ("wheel: an empty description", [root(wheel, data(["description": ""]))]),
            ("wheel: a description that is no text", [root(wheel, data(["description": 5]))]),
            ("wheel: a label of 80 family emoji", [root(wheel, data(items(["label": String(repeating: family, count: 80)])))]),
            ("wheel: a label of 81 characters", [root(wheel, data(items(["label": String(repeating: "a", count: 81)])))]),
            ("wheel: no weight", [root(wheel, data(items(["weight": NSNull()])))]),
            ("wheel: weight zero", [root(wheel, data(items(["weight": 0])))]),
            ("wheel: lose that is no yes or no", [root(wheel, data(items(["lose": "yes"])))]),
            ("wheel: lose is false", [root(wheel, data(items(["lose": false])))]),
            ("wheel: an item ID used twice", [root(wheel, data(items(["id": "a"])))]),
            ("wheel: one item", [root(wheel, data(["items": [["id": "a", "label": "Pizza", "weight": 1] as Object]]))]),
            ("wheel: no plays", [root(wheel, data(["max_plays": 0]))]),
        ]
    }

    static func cards() -> [(String, [Event])] {
        func start(_ change: Object = [:], by sender: String = ann) -> Event {
            root(card, (["card_id": "0b1c2d3e-card", "template": "coffee", "category": "service", "title": "One coffee", "art": ["template": "coffee"], "recipient": bob] as Object)
                .merging(change) { $1 }, by: sender)
        }
        func step(_ op: String, by sender: String = bob, at timestamp: Int64, note: Any? = nil, as transport: Transport = .text, opID: String? = nil) -> Event {
            self.op(card, op, note.map { ["note": $0] } ?? Object(), "\(op)\(timestamp)", by: sender, at: timestamp, as: transport, opID: opID)
        }
        return [
            ("card: from issued to confirmed, with a dispute", [
                start(), step("accept", at: 2_000), step("redeem", at: 2_100, note: " Saturday? "), step("fulfill", by: ann, at: 2_200), step("dispute", at: 2_300, note: ""),
                step("fulfill", by: ann, at: 2_400), step("confirm", at: 2_500), step("redeem", at: 2_600),
            ]),
            ("card: declined", [start(), step("reject", at: 2_000), step("accept", at: 2_100)]),
            ("card: withdrawn", [start(), step("cancel", by: ann, at: 2_000), step("accept", at: 2_100)]),
            ("card: steps by the wrong person", [start(), step("accept", by: ann, at: 2_000), step("cancel", at: 2_100), step("accept", by: eve, at: 2_200)]),
            ("card: a third person cannot use up an op_id", [start(), step("accept", by: eve, at: 2_000, opID: "same"), step("accept", at: 2_100, opID: "same")]),
            ("card: a silent step does not count", [start(), step("accept", at: 2_000, as: .silent), step("accept", at: 2_100, as: .notice)]),
            ("card: a note of 200 family emoji", [start(), step("accept", at: 2_000, note: String(repeating: family, count: 200))]),
            ("card: a step whose note is too long", [start(), step("accept", at: 2_000, note: String(repeating: "a", count: 201))]),
            ("card: a step whose note is no text", [start(), step("accept", at: 2_000, note: 5)]),
            ("card: a step without a note", [start(), step("accept", at: 2_000, note: NSNull())]),
            ("card: accepted too late", [start(["expires_at": 1_999]), step("accept", at: 2_000)]),
            ("card: accepted in the last moment, redeemed too late", [start(["expires_at": 2_000]), step("accept", at: 2_000), step("redeem", at: 2_001)]),
            ("card: redeemed in time and finished later", [start(["expires_at": 2_100]), step("accept", at: 2_000), step("redeem", at: 2_100), step("fulfill", by: ann, at: 9_000)]),
            ("card: for oneself", [start(["recipient": ann])]),
            ("card: an unknown category looks like a gift", [start(["category": "voucher"])]),
            ("card: spaces, a description and an emoji", [start(["title": " One coffee ", "description": " Any size ", "art": ["template": "coffee", "emoji": family]])]),
            ("card: an empty description", [start(["description": ""])]),
            ("card: a description that is no text", [start(["description": 5])]),
            ("card: an emoji that is no text", [start(["art": ["template": "coffee", "emoji": 5] as Object])]),
            ("card: nine emoji", [start(["art": ["template": "coffee", "emoji": String(repeating: "☕️", count: 9)]])]),
            ("card: no picture", [start(["art": NSNull()])]),
            ("card: used once", [start(["uses": 1])]),
            ("card: uses is null", [start(["uses": NSNull(), "expires_at": NSNull(), "description": NSNull()])]),
            ("card: used twice", [start(["uses": 2])]),
            ("card: a title of 81 characters", [start(["title": String(repeating: "a", count: 81)])]),
        ]
    }

    static func origins() -> [(String, [Event])] {
        let edit = { (id: String, text: String, time: Int64) in op(list, "item.edit", ["item": "milk", "text": text], id, at: time, opID: "same") }
        let spend: Object = ["expense": ["id": "x", "payer": bob, "amount_minor": 900, "description": "Taxi", "split": ["type": "equal", "among": [ann, bob]]] as Object]
        let lunch = root(wheel, ["title": "Lunch", "items": [["id": "a", "label": "Pizza", "weight": 1], ["id": "b", "label": "Soup", "weight": 1]] as [Object], "max_plays": 1] as Object)
        let coffee = root(card, ["card_id": "0b1c2d3e-card", "template": "coffee", "category": "service", "title": "One coffee", "art": ["template": "coffee"], "recipient": bob] as Object)
        let trip = root(ledger, ["title": "Trip", "currency": "EUR"] as Object)
        let accept = op(card, "accept", Object(), "a1", by: bob, at: 2_000, as: .text)
        return [
            ("origin: a list nobody can tell the sender of is only text", [from(.unproven, listRoot()), check("c1", at: 2_000)]),
            ("origin: a ledger nobody can tell the sender of is only text", [from(.unproven, trip)]),
            ("origin: a wheel nobody can tell the sender of is only text", [from(.unproven, lunch)]),
            ("origin: a card nobody can tell the sender of is only text", [from(.unproven, coffee), accept]),
            ("origin: a tick nobody can tell the sender of", [listRoot(), from(.unproven, check("c1", at: 2_000))]),
            ("origin: an expense nobody can tell the sender of", [trip, from(.unproven, op(ledger, "expense.add", spend, "e1", by: bob, at: 2_000)),
                                                                  op(ledger, "expense.add", spend, "e2", by: bob, at: 3_000)]),
            ("origin: a spin nobody can tell the sender of uses up nothing", [lunch, from(.unproven, op(wheel, "wheel.spin", Object(), "s1", by: bob, at: 2_000)),
                                                                             op(wheel, "wheel.spin", Object(), "s2", by: bob, at: 3_000)]),
            ("origin: a card step nobody can tell the sender of", [coffee, from(.unproven, accept)]),
            ("origin: a doubtful copy of an op_id doesn't replace the real one", [listRoot(), from(.unproven, edit("e1", "Doubtful", 2_000)), edit("e2", "Real", 3_000)]),
            ("origin: in a room that isn't encrypted everything counts", [from(.clear, listRoot()), from(.clear, check("c1", at: 2_000))]),
            ("origin: dice show no more than a message does", [from(.unproven, root("play.dice", ["sides": 6, "values": [3]] as Object))]),
        ]
    }

    static func others() -> [(String, [Event])] {
        func dice(_ sides: Any, _ values: Any) -> [Event] { [root("play.dice", ["sides": sides, "values": values])] }
        func notice(_ change: Object = [:]) -> [Event] {
            [root("manage.coin", (["ledger": "$genesis", "seq": 3, "hash": String(repeating: "0a", count: 32), "from": bob, "to": carol, "amount": 30, "code": "STAR", "decimals": 0] as Object)
                .merging(change) { $1 })]
        }
        return [
            ("dice: two of six", dice(6, [3, 5])), ("dice: a value too high", dice(6, [7])), ("dice: three sides", dice(3, [1])), ("dice: six dice", dice(6, [1, 1, 1, 1, 1, 1])),
            ("dice: a value that is text", dice(6, ["1"])),
            ("points notice", notice()), ("points notice: the ledger is no event", notice(["ledger": "genesis"])), ("points notice: a hash in capitals", notice(["hash": String(repeating: "0A", count: 32)])),
            ("points notice: to oneself", notice(["to": bob])), ("points notice: nothing", notice(["amount": 0])), ("points notice: a code in small letters", notice(["code": "star"])),
            ("points notice: seven decimals", notice(["decimals": 7])),
        ]
    }

    // MARK: Results

    static func expected(_ events: [Event]) -> Object {
        let decoded = events.compactMap { event -> InteractiveEvent? in
            guard let envelope = InteractiveCodec.decode(type: event.type, content: event.content), let id = try? EventID(event.id),
                  let sender = try? UserID(event.sender) else { return nil }
            return InteractiveEvent(eventID: id, sender: sender, timestamp: event.timestamp, envelope: envelope, isRedacted: event.redacted, origin: event.origin)
        }
        // A message shown as its fallback text has no entry.
        var results = Object()
        for (id, object) in InteractiveTimelineState(decoded).objects { results[id.rawValue] = summary(object) }
        return results
    }

    static func summary(_ object: InteractiveTimelineState.Object) -> Object? {
        switch object {
        case .dice(let roll): ["kind": "dice", "sides": roll.sides, "values": roll.values]
        case .list(let state): summary(state)
        case .ledger(let state): summary(state)
        case .wheel(let state): summary(state)
        case .card(let state): summary(state)
        case .coinTransfer(let notice):
            ["kind": "coinNotice", "ledger": notice.ledger, "seq": notice.seq, "hash": notice.hash, "from": notice.from, "to": notice.to, "amount": notice.amount,
             "code": notice.code, "decimals": notice.decimals]
        case .effect, .fallback: nil
        }
    }

    static func summary(_ state: ListModule.State) -> Object {
        let items = state.items.map { item in
            ConformanceFile.object(["id": item.id, "text": item.text, "creator": item.creator.rawValue, "checked": item.isChecked, "checkedBy": item.checkedBy?.rawValue,
                                    "assignee": item.assignee?.rawValue, "due": item.due])
        }
        return ["kind": "list", "title": state.title, "mode": state.mode.rawValue, "creator": state.creator.rawValue, "closed": state.isClosed, "items": items]
    }

    static func summary(_ state: LedgerModule.State) -> Object {
        let entries = state.entries.map { entry -> Object in
            let (text, amount): (String, Int64) = switch entry.value {
            case .expense(let expense): (expense.description, expense.amountMinor)
            case .settlement(let settlement): ("\(settlement.from) > \(settlement.to)", settlement.amountMinor)
            }
            return ["id": entry.id, "text": text, "amount": amount, "addedBy": entry.addedBy.rawValue, "voided": entry.isVoided]
        }
        return ["kind": "ledger", "title": state.title, "currency": state.currency, "creator": state.creator.rawValue, "entries": entries,
                "balances": Dictionary(uniqueKeysWithValues: state.balances.map { ($0.key.rawValue, $0.value) }),
                "transfers": state.settleUp.map { "\($0.from.rawValue) > \($0.to.rawValue) \($0.amountMinor)" }]
    }

    static func summary(_ state: WheelModule.State) -> Object {
        let items: [Object] = state.items.map { ["id": $0.id, "label": $0.label, "weight": $0.weight, "lose": $0.isLose] }
        // Where the pointer stops, in millionths: whole numbers read the same everywhere.
        let spins: [Object] = state.spins.map {
            ["eventID": $0.id.rawValue, "user": $0.user.rawValue, "item": $0.itemID, "offset": Int(($0.offset * 1_000_000).rounded()), "opID": $0.opID]
        }
        return ConformanceFile.object(["kind": "wheel", "title": state.title, "description": state.description, "maxPlays": state.maxPlays, "creator": state.creator.rawValue,
                                       "items": items, "spins": spins, "rejected": state.rejectedOpIDs.sorted()])
    }

    static func summary(_ state: CardModule.State) -> Object {
        let history = state.history.map { ConformanceFile.object(["op": $0.op.rawValue, "sender": $0.sender.rawValue, "timestamp": $0.timestamp, "note": $0.note]) }
        return ConformanceFile.object([
            "kind": "card", "cardID": state.root.cardID, "template": state.root.template, "category": state.root.knownCategory.rawValue, "title": state.root.title,
            "description": state.root.description, "artTemplate": state.root.art.template, "emoji": state.root.art.emoji, "issuer": state.issuer.rawValue,
            "recipient": state.recipient.rawValue, "issuedAt": state.issuedAt, "expiresAt": state.root.expiresAt, "phase": state.phase.rawValue,
            "statusAfterExpiry": state.root.expiresAt.map { state.status(at: $0 + 1).rawValue }, "history": history,
        ])
    }
}
