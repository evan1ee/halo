import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("HaloBadge notice")
struct HaloBadgeNoticeTests {
    // swiftlint:disable:next force_try
    private let award = try! EventID("$award:x.org")

    @Test func roundTripsWhatTheServiceSends() throws {
        let bob = try UserID("@bob:x.org"), carol = try UserID("@carol:y.org")
        let notice = HaloBadgeNotice.awarded(award, to: [bob, carol])
        let content = try #require(String(data: notice.contentJSON, encoding: .utf8))
        let event = Data(#"{"type":"m.room.message","sender":"@alice:x.org","content":\#(content)}"#.utf8)
        #expect(HaloBadgeNoticeRef.decode(eventJSON: event) == HaloBadgeNoticeRef(award: award, recipients: [bob, carol]))
    }

    @Test func ignoresOrdinaryAndMalformedMessages() {
        for json in [
            #"{"content":{"msgtype":"m.text","body":"hi"}}"#,
            #"{"content":{"one.mbm.halo.badge.notify":{"award":"not an id"}}}"#,
            #"{"content":{"one.mbm.halo.badge.notify":"$award:x.org"}}"#,
            #"{"content":"x"}"#,
            "not json",
        ] {
            #expect(HaloBadgeNoticeRef.decode(eventJSON: Data(json.utf8)) == nil, "\(json)")
        }
    }

    @Test func dropsInvalidMentionsAndCapsThem() throws {
        let ids = (0..<80).map { #""@u\#($0):x.org""# }.joined(separator: ",")
        let json = #"{"content":{"one.mbm.halo.badge.notify":{"award":"$award:x.org"},"m.mentions":{"user_ids":["nope",\#(ids)]}}}"#
        let notice = try #require(HaloBadgeNoticeRef.decode(eventJSON: Data(json.utf8)))
        #expect(notice.recipients.count <= HaloBadgeProtocol.maximumRecipients)
        #expect(!notice.recipients.contains { $0.rawValue == "nope" })
    }

    @Test func bodyNamesNeitherBadgeNorRecipient() throws {
        let notice = HaloBadgeNotice.awarded(award, to: [try UserID("@bob:x.org")])
        #expect(!notice.body.contains("bob"))
        #expect(!notice.body.lowercased().contains("you"))
    }
}
