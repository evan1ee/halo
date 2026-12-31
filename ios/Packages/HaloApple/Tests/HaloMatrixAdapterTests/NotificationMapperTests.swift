import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

@Suite("NotificationMapper")
struct NotificationMapperTests {
    @Test("a direct chat shows the sender as the title, a group the room with the sender in the body")
    func shaping() {
        #expect(NotificationMapper.shape(sender: "Alice", room: "Team", isDirect: true, text: "hi") == NotificationDisplay(title: "Alice", body: "hi"))
        #expect(NotificationMapper.shape(sender: "Alice", room: "Team", isDirect: false, text: "hi") == NotificationDisplay(title: "Team", body: "Alice: hi"))
    }

    @Test("message types become short, content-free labels except for text-like bodies")
    func text() {
        #expect(NotificationMapper.text(of: .text(content: TextMessageContent(body: "hello", formatted: nil))) == "hello")
        #expect(NotificationMapper.text(of: .other(msgtype: "m.custom", body: "x")) == "x")
    }

    @Test("a missing event is not found; filtered and redacted events are suppressed")
    func statuses() throws {
        #expect(throws: HaloError.notFound) { try NotificationMapper.result(.eventNotFound) }
        #expect(try NotificationMapper.result(.eventFilteredOut) == .suppressed)
        #expect(try NotificationMapper.result(.eventRedacted) == .suppressed)
    }

    @Test("R-02: rawEventTimestamp extracts origin_server_ts from undecryptable and invite event JSON")
    func rawEventTimestamp() {
        let encrypted = #"{"type":"m.room.encrypted","origin_server_ts":1700000000500,"content":{}}"#
        #expect(NotificationMapper.rawEventTimestamp(encrypted) == Date(timeIntervalSince1970: 1_700_000_000.5))
        #expect(NotificationMapper.rawEventTimestamp(#"{"type":"m.room.encrypted"}"#) == nil)
        #expect(NotificationMapper.rawEventTimestamp("not json") == nil)
    }

    @Test("a Halo Badge notice is a text message carrying the notify key; other messages and types aren't")
    func badgeNotice() {
        let text = MessageType.text(content: TextMessageContent(body: "A badge was awarded in this room.", formatted: nil))
        let notice = #"{"type":"m.room.message","content":{"msgtype":"m.text","one.mbm.halo.badge.notify":{"award":"$a"}}}"#
        #expect(NotificationMapper.isBadgeNotice(text, rawEvent: notice))
        #expect(!NotificationMapper.isBadgeNotice(text, rawEvent: #"{"type":"m.room.message","content":{"msgtype":"m.text"}}"#))
        #expect(!NotificationMapper.isBadgeNotice(.notice(content: NoticeMessageContent(body: "x", formatted: nil)), rawEvent: notice))
    }

    // MARK: The sender on their own (ADR-0048)

    private final class FakeEvent: MatrixRustSDK.TimelineEvent, @unchecked Sendable {
        private let like: MessageLikeEventContent
        private let sender: String

        init(_ like: MessageLikeEventContent, sender: String) {
            self.like = like
            self.sender = sender
            super.init(noHandle: NoHandle())
        }

        required init(unsafeFromHandle handle: UInt64) { fatalError("a fake has no handle") }

        override func content() throws -> TimelineEventContent { .messageLike(content: like) }
        override func senderId() -> String { sender }
        override func timestamp() -> Timestamp { 5_000 }
    }

    private static let text = MessageLikeEventContent.roomMessage(
        messageType: .text(content: TextMessageContent(body: "hi", formatted: nil)), inReplyToEventId: nil)

    private func item(
        _ event: NotificationEvent, isDirect: Bool = false, name: String? = "Alice", isAmbiguous: Bool = false, avatar: String? = "mxc://example.org/photo"
    ) -> NotificationItem {
        NotificationItem(
            event: event, rawEvent: "{}", senderInfo: NotificationSenderInfo(displayName: name, avatarUrl: avatar, isNameAmbiguous: isAmbiguous),
            roomInfo: NotificationRoomInfo(
                displayName: "Team", avatarUrl: nil, canonicalAlias: nil, topic: nil, joinRule: nil, joinedMembersCount: 3, activeServiceMembersCount: 0,
                serviceMembers: [], isEncrypted: true, isDirect: isDirect, isSpace: false, isDm: isDirect, canSendMessage: true),
            isNoisy: nil, hasMention: nil, threadId: nil, actions: nil)
    }

    private func timeline(_ like: MessageLikeEventContent = text, sender: String = "@alice:example.org") -> NotificationEvent {
        .timeline(event: FakeEvent(like, sender: sender))
    }

    private func display(_ result: NotificationFetchResult) throws -> NotificationDisplay {
        guard case .display(let display) = result else { throw HaloError.notFound }
        return display
    }

    @Test("a message carries its sender, photo, room and text beside today's title and body")
    func sender() throws {
        let group = try display(NotificationMapper.result(item(timeline())))
        #expect((group.title, group.body) == ("Team", "Alice: hi"))
        // The app stores photos under the same reference, made from the same address.
        let photo = try #require(MatrixRoomListPort.avatar("mxc://example.org/photo"))
        #expect(group.message == NotificationMessage(
            sender: try UserID("@alice:example.org"), senderName: "Alice", avatar: photo, roomName: "Team", isDirect: false, text: "hi"))

        let direct = try display(NotificationMapper.result(item(timeline(), isDirect: true, avatar: nil)))
        #expect((direct.title, direct.body) == ("Alice", "hi"))
        #expect(direct.message?.isDirect == true)
        #expect(direct.message?.avatar == nil)
        #expect(try display(NotificationMapper.result(item(timeline(.sticker)))).message?.text == "Sticker")
    }

    @Test("a name somebody else in the room uses too comes with the Matrix ID, no name is the Matrix ID; an unusable sender ID means no sender")
    func ambiguousSender() throws {
        #expect(try display(NotificationMapper.result(item(timeline(), isAmbiguous: true))).message?.senderName == "Alice (@alice:example.org)")
        for nameless in [nil, "", " \n"] {
            #expect(try display(NotificationMapper.result(item(timeline(), name: nameless))).message?.senderName == "@alice:example.org")
            #expect(try display(NotificationMapper.result(item(timeline(), name: nameless, isAmbiguous: true))).message?.senderName == "@alice:example.org")
            guard case .encrypted(_, _, _, let message) = NotificationMapper.result(item(timeline(.roomEncrypted), name: nameless)) else {
                Issue.record("not encrypted")
                continue
            }
            #expect(message?.senderName == "@alice:example.org")
        }
        let broken = try display(NotificationMapper.result(item(timeline(sender: "alice"))))
        #expect(broken.message == nil)
        #expect(broken.body == "Alice: hi")
    }

    @Test("a message this device can't read names its sender but has no text; an invitation has no sender")
    func encryptedAndInvite() throws {
        guard case .encrypted(let room, _, _, let message) = NotificationMapper.result(item(timeline(.roomEncrypted))) else {
            Issue.record("not encrypted")
            return
        }
        #expect(room == "Team")
        #expect(message?.senderName == "Alice")
        #expect(message?.text.isEmpty == true)

        let invite = try display(NotificationMapper.result(item(.invite(sender: "@alice:example.org"))))
        #expect(invite.isInvite)
        #expect((invite.title, invite.body) == ("Team", "Alice invited you"))
        #expect(invite.message == nil)
    }
}
