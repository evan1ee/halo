import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

@Suite("Sender origin")
struct SenderOriginTests {
    @Test("Only a device its sender's identity signed proves who sent something", arguments: [
        (ShieldState.none, SenderOrigin.proven), (.grey(code: .unsignedDevice), .unproven), (.red(code: .unsignedDevice), .unproven),
        (.red(code: .unknownDevice), .unproven), (.grey(code: .authenticityNotGuaranteed), .unproven), (.red(code: .verificationViolation), .unproven),
        (.red(code: .unverifiedIdentity), .unproven), (.red(code: .mismatchedSender), .notTheirs), (.red(code: .sentInClear), .notTheirs),
    ])
    func shields(shield: ShieldState, expected: SenderOrigin) {
        #expect(SenderOrigin(shield: shield) == expected)
        #expect(EventOrigin(shield: shield) == (expected == .proven ? .proven : .unproven))
        // In a room that isn't encrypted the SDK gives no shield; a doubt it does have stays one.
        #expect(EventOrigin(shield: shield, inEncryptedRoom: false) == (expected == .proven ? .clear : .unproven))
    }

    @Test("A live event without encryption counts only in a room that isn't encrypted")
    func liveCleartext() {
        #expect(EventOrigin(live: nil, inEncryptedRoom: true) == .unproven)
        #expect(EventOrigin(live: nil, inEncryptedRoom: false) == .clear)
    }

    // MARK: What the readers make of it

    private final class Provider: LazyTimelineItemProvider, @unchecked Sendable {
        let json: String, shield: ShieldState
        init(json: String, shield: ShieldState) {
            (self.json, self.shield) = (json, shield)
            super.init(noHandle: NoHandle())
        }
        required init(unsafeFromHandle handle: UInt64) { fatalError("not used") }
        override func latestJson() -> String? { json }
        override func debugInfo() -> EventTimelineItemDebugInfo { EventTimelineItemDebugInfo(model: "", originalJson: json, latestEditJson: nil) }
        override func getShields(strict: Bool) -> ShieldState { strict ? .red(code: .unverifiedIdentity) : shield }
    }

    private final class Item: MatrixRustSDK.TimelineItem, @unchecked Sendable {
        let event: EventTimelineItem
        init(_ event: EventTimelineItem) {
            self.event = event
            super.init(noHandle: NoHandle())
        }
        required init(unsafeFromHandle handle: UInt64) { fatalError("not used") }
        override func asEvent() -> EventTimelineItem? { event }
    }

    private func item(_ id: String, _ kind: MsgLikeKind, json: String, _ shield: ShieldState) -> EventTimelineItem {
        EventTimelineItem(
            isRemote: true, eventOrTransactionId: .eventId(eventId: id), sender: "@alice:x.org", senderProfile: .unavailable,
            forwarder: nil, forwarderProfile: nil, isOwn: false, isEditable: false,
            content: .msgLike(content: MsgLikeContent(kind: kind, inReplyTo: nil, threadRoot: nil, threadSummary: nil)), reactions: [],
            eventTypeRaw: nil, timestamp: 1, localSendState: nil, editSendState: nil, redactionSendState: nil, redactionReason: nil,
            localCreatedAt: nil, readReceipts: [:], origin: nil, canBeRepliedTo: false, lazyProvider: Provider(json: json, shield: shield))
    }

    @Test("The timeline and the index say where a list came from, asked again each time the SDK maps it")
    func interactive() throws {
        let room = try RoomID("!r:x.org")
        let json = #"{"type":"m.room.message","content":{"msgtype":"m.text","body":"Groceries","one.mbm.halo.interactive":{"kind":"organize.list","v":1,"data":{"title":"Groceries","mode":"checklist","items":[]}}}}"#
        let kind = MsgLikeKind.message(content: MessageContent(msgType: .text(content: TextMessageContent(body: "Groceries", formatted: nil)), body: "Groceries", isEdited: false, mentions: nil))
        for (shield, origin) in [(ShieldState.red(code: .unsignedDevice), EventOrigin.unproven), (.none, .proven)] {  // signed in between
            let event = item("$origin-list", kind, json: json, shield)
            let shown = TimelineMapper.map(event, ownUserID: "@me:x.org")
            #expect(shown.interactive != nil && shown.origin == origin)
            guard case .message(let entry) = SearchMapper.map(Item(event), room: room, isEncrypted: true) else { Issue.record("expected a message"); return }
            #expect(entry.interactive != nil && entry.origin == origin)
        }
        guard case .message(let clear) = SearchMapper.map(Item(item("$origin-list", kind, json: json, .none)), room: room, isEncrypted: false) else { Issue.record("expected a message"); return }
        #expect(clear.origin == .clear)
    }

    @Test("A badge event says where it came from")
    func badge() throws {
        let type = HaloBadgeEventType.response.rawValue
        let read = { (shield: ShieldState, isEncrypted: Bool) in
            HaloBadgeEventExtractor.event(of: item("$origin-badge", .other(eventType: messageLikeEventTypeFromString(s: type)), json: #"{"type":"\#(type)","content":{}}"#, shield),
                                          room: try RoomID("!r:x.org"), isEncrypted: isEncrypted)?.origin
        }
        #expect(try read(.none, true) == .proven)
        #expect(try read(.red(code: .sentInClear), true) == .unproven)
        #expect(try read(.none, false) == .clear)
    }
}
