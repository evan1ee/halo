import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloMatrixAdapter

/// The offline half of D188: reading the sending device from the SDK's debug dump, and strict content extraction. The contract
/// test `coinLedgerEncrypted` checks the same against a real decrypted event.
@Suite("CoinEventExtractor (M27-2)")
struct CoinEventExtractorTests {
    /// Shaped like `format!("{:#?}", EventTimelineItem)` in the pinned SDK: ruma IDs print as quoted strings (`id_dst.rs`).
    static let dump = """
    EventTimelineItem {
        sender: "@alice:x.org",
        content: MsgLike(
            MsgLikeContent {
                kind: Other(
                    OtherMessageLike {
                        event_type: "one.mbm.halo.coin.settlement",
                    },
                ),
            },
        ),
        kind: Remote(
            RemoteEventTimelineItem {
                event_id: "$e",
                encryption_info: Some(
                    EncryptionInfo {
                        sender: "@alice:x.org",
                        sender_device: Some(
                            "ALICEDEV",
                        ),
                        forwarder: None,
                        verification_state: Verified,
                    },
                ),
            },
        ),
    }
    """

    @Test("The device comes from the item's EncryptionInfo; missing or odd shapes give nil")
    func deviceFromDump() throws {
        let info = try #require(CoinEventExtractor.encryptionInfo(inDebugModel: Self.dump))
        #expect(CoinEventExtractor.senderDevice(inEncryptionInfo: info) == (try? DeviceID("ALICEDEV")))
        #expect(CoinEventExtractor.senderDevice(inEncryptionInfo: "encryption_info: None") == nil)
        #expect(CoinEventExtractor.senderDevice(inEncryptionInfo: "sender_device: None,") == nil)
        #expect(CoinEventExtractor.senderDevice(inEncryptionInfo: #"sender_device: Some(Foo("X"))"#) == nil)
        #expect(CoinEventExtractor.senderDevice(inEncryptionInfo: #"sender_device: Some("ONE")"#) == (try? DeviceID("ONE")))
    }

    @Test("Content is taken strictly: a fraction or a duplicate key anywhere leaves an empty (malformed) object")
    func strictContent() throws {
        let good = #"{"type":"one.mbm.halo.coin.intent","sender":"@b:x","origin_server_ts":1733300000000,"content":{"v":1,"amount":5}}"#
        #expect(CoinEventExtractor.content(ofEvent: good) == Data(#"{"amount":5,"v":1}"#.utf8))
        let fraction = #"{"type":"t","content":{"v":1,"amount":5.0}}"#
        #expect(CoinEventExtractor.content(ofEvent: fraction) == Data("{}".utf8))
        let duplicate = #"{"type":"t","content":{"v":1,"v":2}}"#
        #expect(CoinEventExtractor.content(ofEvent: duplicate) == Data("{}".utf8))
        #expect(CoinEventExtractor.content(ofEvent: "not json") == Data("{}".utf8))
    }

    @Test("The timeline filter admits exactly the four Coin types besides the default events")
    func filterTypes() {
        #expect(Set(CoinEventExtractor.eventTypes) == Set(CoinEventType.allCases.map(\.rawValue)))
        #expect(CoinEventExtractor.eventTypes.count == 4)
    }
}
