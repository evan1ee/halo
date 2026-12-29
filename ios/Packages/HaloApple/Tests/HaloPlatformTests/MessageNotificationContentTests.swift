import Foundation
import HaloDomain
import HaloFoundation
import Intents
import Synchronization
import Testing
import UserNotifications
@testable import HaloPlatform

@Suite("MessageNotificationContent (ADR-0048)")
struct MessageNotificationContentTests {
    private let account = try! UserID("@me:example.org")
    private let room = try! RoomID("!room:example.org")
    private let photo = MediaRef(token: "photo")
    private let plain = MessageNotificationContent.Plain(title: "Team", body: "Alice: hi")

    private func message(isDirect: Bool, text: String = "hi") throws -> NotificationMessage {
        NotificationMessage(
            sender: try UserID("@alice:example.org"), senderName: "Alice", avatar: photo, roomName: "Team", isDirect: isDirect, text: text)
    }

    /// What the extension has before the text is filled in.
    private var base: UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.badge = 7
        content.sound = .default
        content.userInfo = ["room_id": room.rawValue, "halo_account": "tag"]
        return content
    }

    private func builder(
        accountName: String? = nil, account: UserID? = nil, photo: @escaping (MediaRef) -> Data? = { _ in nil },
        style: @escaping MessageNotificationContent.Style = { try $0.updating(from: $1) }
    ) -> MessageNotificationContent {
        MessageNotificationContent(account: account ?? self.account, accountName: accountName, room: room, photo: photo, style: style)
    }

    private func expectKept(_ content: UNNotificationContent) {
        #expect(content.badge == 7)
        #expect(content.sound == .default)
        #expect(content.userInfo["halo_account"] as? String == "tag")
        #expect(content.threadIdentifier == room.rawValue)
        #expect(content.categoryIdentifier == NotificationActions.messageCategory)
    }

    @Test("a direct message names the sender and has no second line; Reply, thread, badge and account tag stay")
    func direct() throws {
        let content = builder().content(from: base, plain: plain, message: try message(isDirect: true), locked: nil)
        #expect((content.title, content.subtitle, content.body) == ("Alice", "", "hi"))
        expectKept(content)
        let intent = builder().intent(for: try message(isDirect: true))
        #expect(intent.sender?.displayName == "Alice")
        #expect(intent.speakableGroupName == nil)
        #expect(intent.recipients == nil)
    }

    @Test("a group message names the sender and the group, with the text alone")
    func group() throws {
        let content = builder().content(from: base, plain: plain, message: try message(isDirect: false), locked: nil)
        #expect((content.title, content.subtitle, content.body) == ("Alice", "Team", "hi"))
        expectKept(content)
        let intent = builder().intent(for: try message(isDirect: false))
        #expect(intent.speakableGroupName?.spokenPhrase == "Team")
        #expect(intent.recipients?.count == 1, "iOS leaves the group's name out without a recipient")
    }

    @Test("the inactive account stays visible where iOS puts the group's name, in direct chats too")
    func inactiveAccount() throws {
        let work = builder(accountName: "Work")
        #expect(work.intent(for: try message(isDirect: false)).speakableGroupName?.spokenPhrase == "Team · Work")
        let direct = work.intent(for: try message(isDirect: true))
        #expect(direct.speakableGroupName?.spokenPhrase == "Work")
        #expect(direct.recipients?.count == 1)
        #expect(work.content(from: base, plain: plain, message: nil, locked: nil).subtitle == "Work")
    }

    @Test("iOS gets no Matrix IDs, and one room in two accounts is two conversations")
    func identifiers() throws {
        let group = try message(isDirect: false)
        let mine = builder().intent(for: group), again = builder().intent(for: group)
        let other = builder(account: try UserID("@other:example.org")).intent(for: group)
        #expect(mine.conversationIdentifier == again.conversationIdentifier)
        #expect(mine.conversationIdentifier != other.conversationIdentifier)
        for value in [mine.conversationIdentifier, mine.sender?.personHandle?.value, mine.recipients?.first?.personHandle?.value] {
            #expect(value?.contains("example.org") == false)
        }
    }

    @Test("the sender's stored photo is used; without one the message still names the sender")
    func photos() throws {
        let picture = try testPicture(width: 8, height: 8)
        let asked = Mutex<[MediaRef]>([])
        let with = builder(photo: { ref in
            asked.withLock { $0.append(ref) }
            return picture
        })
        #expect(with.intent(for: try message(isDirect: true)).sender?.image != nil)
        #expect(asked.withLock { $0 } == [photo])
        let without = builder().intent(for: try message(isDirect: true))
        #expect(without.sender?.image == nil)
        #expect(without.sender?.displayName == "Alice")
    }

    @Test("when iOS refuses the intent, or there is no sender (an invitation), the notification is today's")
    func fallback() throws {
        struct Refused: Error {}
        let refused = builder(accountName: "Work", style: { _, _ in throw Refused() })
            .content(from: base, plain: plain, message: try message(isDirect: false), locked: nil)
        let invitation = builder(accountName: "Work").content(from: base, plain: plain, message: nil, locked: nil)
        for content in [refused, invitation] {
            #expect((content.title, content.subtitle, content.body) == ("Team", "Work", "Alice: hi"))
            expectKept(content)
        }
    }

    @Test("with App Lock on there is no intent, name, account, photo, thread or reply")
    func appLock() throws {
        let touched = Mutex(false)
        let locked = builder(
            accountName: "Work",
            photo: { _ in
                touched.withLock { $0 = true }
                return nil
            },
            style: { content, _ in
                touched.withLock { $0 = true }
                return content
            })
        let earlier = try #require(base.mutableCopy() as? UNMutableNotificationContent)
        earlier.subtitle = "Work"  // set before App Lock was turned on
        let content = locked.content(
            from: earlier, plain: plain, message: try message(isDirect: false), locked: .init(title: "Halo", body: "New message"))
        #expect((content.title, content.subtitle, content.body) == ("Halo", "", "New message"))
        #expect(content.threadIdentifier.isEmpty)
        #expect(content.categoryIdentifier.isEmpty)
        #expect(content.badge == 7)
        #expect(!touched.withLock { $0 })
    }
}
