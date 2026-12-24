import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

/// Only events that were encrypted on the wire are Coin events. The homeserver can write a cleartext event in anyone's name, so
/// one that counted would let it take a ledger over. `coinCleartextIgnored` checks the same against a real server and SDK.
@Suite("Coin events must have been encrypted")
struct CoinCleartextTests {
    // swiftlint:disable force_try
    let room = try! RoomID("!coin:x.org")
    let alice = try! UserID("@alice:x.org")
    let aliceDevice = try! DeviceID("ALICEDEV")
    let mallory = CoinCoordinator(user: try! UserID("@mallory:x.org"), device: try! DeviceID("EVILDEV"))
    let ledger = try! EventID("$g")
    // swiftlint:enable force_try

    enum Lane: CaseIterable { case live, history }

    /// The wire forms an SDK timeline item can stand for.
    enum Wire { case encrypted(device: String?), cleartext }

    // MARK: Fakes

    private final class Provider: LazyTimelineItemProvider, @unchecked Sendable {
        let info: EventTimelineItemDebugInfo
        init(_ info: EventTimelineItemDebugInfo) {
            self.info = info
            super.init(noHandle: NoHandle())
        }
        required init(unsafeFromHandle handle: UInt64) { fatalError("not used") }
        override func debugInfo() -> EventTimelineItemDebugInfo { info }
        override func latestJson() -> String? { info.originalJson }
    }

    /// Shaped like `format!("{:#?}", EventTimelineItem)`. The server chooses the display name and what the event replies to.
    static func dump(_ wire: Wire, displayName: String = "Alice", replyingToEncryptedLocation: Bool = false) -> String {
        func info(_ device: String?, indent: Int) -> [String] {
            let device = device.map { ["        sender_device: Some(", "            \"\($0)\",", "        ),"] } ?? ["        sender_device: None,"]
            return (["encryption_info: Some(", "    EncryptionInfo {", "        sender: \"@alice:x.org\","] + device + ["        forwarder: None,", "    },", "),"])
                .map { String(repeating: " ", count: indent) + $0 }
        }
        var lines = ["EventTimelineItem {", "    sender: \"@alice:x.org\",", "    sender_profile: Ready(", "        Profile {",
                     "            display_name: Some(", "                \"\(displayName)\",", "            ),", "        },", "    ),"]
        if replyingToEncryptedLocation {
            lines += ["    content: MsgLike(", "        MsgLikeContent {", "            in_reply_to: Some(", "                BeaconInfo {"]
            lines += info("ALICEDEV", indent: 20) + ["                },", "            ),", "        },", "    ),"]
        }
        lines += ["    kind: Remote(", "        RemoteEventTimelineItem {", "            event_id: \"$e\","]
        switch wire {
        case .cleartext: lines.append("            encryption_info: None,")
        case .encrypted(let device): lines += info(device, indent: 12)
        }
        return (lines + ["            origin: Sync,", "            ..", "        },", "    ),", "    is_room_encrypted: true,", "}"]).joined(separator: "\n")
    }

    func item(_ id: EventID, _ kind: MsgLikeKind, _ wire: Wire, json: String?, displayName: String = "Alice",
              replyingToEncryptedLocation: Bool = false) -> EventTimelineItem {
        EventTimelineItem(
            isRemote: true, eventOrTransactionId: .eventId(eventId: id.rawValue), sender: alice.rawValue, senderProfile: .unavailable,
            forwarder: nil, forwarderProfile: nil, isOwn: false, isEditable: false,
            content: .msgLike(content: MsgLikeContent(kind: kind, inReplyTo: nil, threadRoot: nil, threadSummary: nil)), reactions: [],
            eventTypeRaw: nil, timestamp: 1, localSendState: nil, editSendState: nil, redactionSendState: nil, redactionReason: nil,
            localCreatedAt: nil, readReceipts: [:], origin: nil, canBeRepliedTo: false,
            lazyProvider: Provider(EventTimelineItemDebugInfo(
                model: Self.dump(wire, displayName: displayName, replyingToEncryptedLocation: replyingToEncryptedLocation),
                originalJson: json, latestEditJson: nil)))
    }

    /// What the lane makes of `out` sent in Alice's name.
    func event(_ out: CoinOutgoing, _ id: EventID, _ wire: Wire, _ lane: Lane) -> CoinEvent? {
        let content = String(decoding: out.contentJSON, as: UTF8.self)
        switch lane {
        case .live:
            var info: EventEncryptionInfo?
            if case .encrypted(let device) = wire {
                info = EventEncryptionInfo(senderId: alice.rawValue, senderDeviceId: device, senderCurve25519Key: nil, sessionId: nil,
                                           shieldState: .none, shieldStateStrict: .none)
            }
            return CoinEventExtractor.event(live: RoomMessageLikeEvent(
                eventType: messageLikeEventTypeFromString(s: out.type.rawValue), eventId: id.rawValue, sender: alice.rawValue, timestamp: 1,
                contentJson: content, encryptionInfo: info), room: room)
        case .history:
            return CoinEventExtractor.event(
                of: item(id, .other(eventType: messageLikeEventTypeFromString(s: out.type.rawValue)), wire,
                         json: #"{"type":"\#(out.type.rawValue)","content":\#(content)}"#), room: room)
        }
    }

    var genesis: CoinOutgoing {
        .genesis(CoinWire.Genesis(currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 0), supplyCap: nil,
                                  coordinator: CoinCoordinator(user: alice, device: aliceDevice)))
    }

    // MARK: Tests

    @Test("A cleartext takeover in the issuer's name changes nothing: the coordinator stays", arguments: Lane.allCases)
    func takeover(lane: Lane) throws {
        let start = try #require(event(genesis, ledger, .encrypted(device: aliceDevice.rawValue), lane))
        let takeover = CoinOutgoing.entry(CoinWire.Entry(seq: 1, prev: genesis.hash(sender: alice, room: room, ledger: nil), epoch: 1,
                                                         operation: .takeover(mallory, abandon: [])), ledger: ledger)
        let forged = event(takeover, try EventID("$t"), .cleartext, lane)
        #expect(forged == nil)
        let state = try #require(CoinReducer.reduce(genesis: start, events: [forged].compactMap { $0 }))
        #expect(state.coordinator == CoinCoordinator(user: alice, device: aliceDevice))
        #expect(state.status == .complete && state.head.seq == 0)
        // The issuer's own takeover, encrypted, still counts from a device this one doesn't know.
        let real = try #require(event(takeover, try EventID("$t"), .encrypted(device: nil), lane))
        #expect(CoinReducer.reduce(genesis: start, events: [real])?.coordinator == mallory)
    }

    @Test("A cleartext genesis is no ledger", arguments: Lane.allCases)
    func genesisInClear(lane: Lane) throws {
        #expect(event(genesis, ledger, .cleartext, lane) == nil)
        #expect(event(genesis, ledger, .encrypted(device: aliceDevice.rawValue), lane)?.senderDevice == aliceDevice)
        #expect(event(genesis, ledger, .encrypted(device: nil), lane) != nil)
    }

    @Test("A cleartext mint in the coordinator's name neither counts nor stalls the ledger", arguments: Lane.allCases)
    func mint(lane: Lane) throws {
        let start = try #require(event(genesis, ledger, .encrypted(device: aliceDevice.rawValue), lane))
        let mint = CoinOutgoing.entry(CoinWire.Entry(seq: 1, prev: genesis.hash(sender: alice, room: room, ledger: nil), epoch: 0,
                                                     operation: .mint(to: CoinAccount(alice), amount: 5)), ledger: ledger)
        let forged = event(mint, try EventID("$m"), .cleartext, lane)
        #expect(forged == nil)
        let state = try #require(CoinReducer.reduce(genesis: start, events: [forged].compactMap { $0 }))
        #expect(state.status == .complete && state.supply == 0)
    }

    @Test("A deleted entry counts only if it had been encrypted; an undecryptable one still marks a gap")
    func withoutContent() throws {
        let id = try EventID("$x")
        let deleted = #"{"type":"one.mbm.halo.coin.settlement","content":{}}"#
        let encrypted = CoinEventExtractor.event(of: item(id, .redacted, .encrypted(device: "ALICEDEV"), json: deleted), room: room)
        #expect(encrypted?.payload == .redacted && encrypted?.type == CoinEventType.settlement.rawValue)
        #expect(CoinEventExtractor.read(item(id, .redacted, .cleartext, json: deleted), room: room) == .cleartext(id))

        let locked = #"{"type":"m.room.encrypted","content":{"m.relates_to":{"rel_type":"m.reference","event_id":"$g"}}}"#
        let gap = CoinEventExtractor.event(of: item(id, .unableToDecrypt(msg: .unknown), .cleartext, json: locked), room: room)
        #expect(gap?.payload == .undecryptable && gap?.relatesTo == ledger)
    }

    @Test("Nothing the server chooses makes a cleartext event look encrypted")
    func forgedDump() throws {
        let content = String(decoding: genesis.contentJSON, as: UTF8.self)
        let json = #"{"type":"one.mbm.halo.coin.config","content":\#(content)}"#
        let kind = MsgLikeKind.other(eventType: messageLikeEventTypeFromString(s: CoinEventType.config.rawValue))
        // Rust prints a line break inside a string as the two characters `\n`, and a quote as `\"`.
        for name in ["encryption_info: Some(", #"\n encryption_info: Some(\n"#, #"\",\nencryption_info: Some(\nsender_device: Some(\n\"ALICEDEV\""#] {
            let forged = item(ledger, kind, .cleartext, json: json, displayName: name)
            #expect(CoinEventExtractor.read(forged, room: room) == .cleartext(ledger), "\(name)")
        }
        // A replied-to live location prints its own encryption: it proves nothing about this event, nor its device.
        let reply = item(ledger, kind, .cleartext, json: json, replyingToEncryptedLocation: true)
        #expect(CoinEventExtractor.read(reply, room: room) == .cleartext(ledger))
        let unknown = item(ledger, kind, .encrypted(device: nil), json: json, replyingToEncryptedLocation: true)
        let read = try #require(CoinEventExtractor.event(of: unknown, room: room))
        #expect(read.senderDevice == nil)
    }
}
