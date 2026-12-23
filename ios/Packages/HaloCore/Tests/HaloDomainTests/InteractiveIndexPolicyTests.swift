import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// What the search lanes copy into the card index (ADR-0030): only indexed kinds, read from the decrypted content JSON.
@Suite("InteractiveIndexPolicy (M25)")
struct InteractiveIndexPolicyTests {
    func content(kind: String, extra: String = "") -> String {
        """
        {"msgtype":"m.text","body":"hi",\(extra)"one.mbm.halo.interactive":{"kind":"\(kind)","v":1,"data":{"x":1}}}
        """
    }

    @Test("a card root and a card step are read from the content JSON; other kinds and plain messages are not")
    func envelopes() throws {
        #expect(InteractiveIndexPolicy.indexedKinds == [.card, .list, .ledger])
        let root = try #require(InteractiveIndexPolicy.envelope(ofMessageContent: content(kind: "give.card")))
        #expect(root.role == .root && root.kind == .card && root.relatesTo == nil)
        let stepJSON = """
            {"msgtype":"m.text","body":"x","m.relates_to":{"rel_type":"m.reference","event_id":"$card"},
             "one.mbm.halo.interactive":{"kind":"give.card","v":1,"op":"accept","op_id":"a1","data":{}}}
            """
        let cardID = try EventID("$card")
        let step = try #require(InteractiveIndexPolicy.envelope(ofMessageContent: stepJSON))
        #expect(step.role == .notifyUpdate && step.op == "accept" && step.relatesTo == cardID)
        #expect(InteractiveIndexPolicy.envelope(ofMessageContent: content(kind: "organize.list"))?.kind == .list)
        #expect(InteractiveIndexPolicy.envelope(ofMessageContent: content(kind: "play.dice")) == nil)
        #expect(InteractiveIndexPolicy.envelope(ofMessageContent: #"{"msgtype":"m.text","body":"hello"}"#) == nil)
        #expect(InteractiveIndexPolicy.envelope(ofMessageContent: "not json one.mbm.halo.interactive") == nil)
    }

    @Test("an entry with a card envelope survives the encrypted holding file's encoding")
    func entryCodable() throws {
        let envelope = try #require(InteractiveIndexPolicy.envelope(ofMessageContent: content(kind: "give.card")))
        let entry = SearchIndexEntry(
            room: try RoomID("!r:x.org"), event: try EventID("$e"), sender: try UserID("@a:x.org"), senderName: nil, threadRoot: nil,
            timestamp: Date(timeIntervalSince1970: 12), content: SearchableContent(kind: .message, body: "hi"), interactive: envelope)
        let decoded = try JSONDecoder().decode(SearchIndexEntry.self, from: JSONEncoder().encode(entry))
        #expect(decoded == entry && decoded.interactive == envelope)
        let plain = SearchIndexEntry(
            room: entry.room, event: entry.event, sender: entry.sender, senderName: nil, threadRoot: nil, timestamp: entry.timestamp, content: entry.content)
        #expect(plain.interactive == nil)
        #expect(try JSONDecoder().decode(SearchIndexEntry.self, from: JSONEncoder().encode(plain)) == plain)
    }
}
