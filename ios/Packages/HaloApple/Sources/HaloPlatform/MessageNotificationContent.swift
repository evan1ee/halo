import CryptoKit
import Foundation
import HaloDomain
import HaloFoundation
import Intents
import UserNotifications

/// Fills a message's notification: with the sender's name and photo as an Apple communication notification where possible, and
/// with the ready-made title and body otherwise.
///
/// The intent only styles this one notification. It is never donated: a donation would give Siri, Spotlight and Contacts who
/// writes to whom and what they wrote.
public struct MessageNotificationContent {
    /// The ready-made text, complete on its own.
    public struct Plain {
        public let title: String
        public let body: String

        public init(title: String, body: String) {
            self.title = title
            self.body = body
        }
    }

    typealias Style = (UNNotificationContent, INSendMessageIntent) throws -> UNNotificationContent

    let account: UserID
    /// Set for an account that isn't the one shown in the app.
    let accountName: String?
    let room: RoomID
    let photo: (MediaRef) -> Data?
    let style: Style

    public init(account: UserID, accountName: String?, room: RoomID, photo: @escaping (MediaRef) -> Data?) {
        self.init(account: account, accountName: accountName, room: room, photo: photo, style: { try $0.updating(from: $1) })
    }

    init(account: UserID, accountName: String?, room: RoomID, photo: @escaping (MediaRef) -> Data?, style: @escaping Style) {
        self.account = account
        self.accountName = accountName
        self.room = room
        self.photo = photo
        self.style = style
    }

    /// - Parameters:
    ///   - base: carries the badge, sound and user info; they are kept.
    ///   - locked: what to show instead of everything else; set while App Lock is on.
    /// - Returns: what to deliver. It must not be changed afterwards, or iOS drops the style.
    public func content(from base: UNNotificationContent, plain: Plain, message: NotificationMessage?, locked: Plain?) -> UNNotificationContent {
        let content = (base.mutableCopy() as? UNMutableNotificationContent) ?? UNMutableNotificationContent()
        if let locked {
            content.title = locked.title
            content.subtitle = ""
            content.body = locked.body
            return content
        }
        content.title = plain.title
        if let accountName { content.subtitle = accountName }
        content.body = plain.body
        content.threadIdentifier = room.rawValue
        content.categoryIdentifier = NotificationActions.messageCategory  // Reply and Mark as read
        guard let message else { return content }
        return styled(content, message: message) ?? content
    }

    private func styled(_ plain: UNNotificationContent, message: NotificationMessage) -> UNNotificationContent? {
        guard let content = plain.mutableCopy() as? UNMutableNotificationContent else { return nil }
        // iOS writes its own title and subtitle; these say the same should it not apply the style.
        content.title = message.senderName
        content.subtitle = place(of: message) ?? ""
        content.body = message.text
        return try? style(content, intent(for: message))
    }

    /// The line under the sender: the group, the inactive account, or both. iOS replaces the subtitle of a communication
    /// notification with the group's name, so that is the only place where the account stays visible.
    func place(of message: NotificationMessage) -> String? {
        let parts = [message.isDirect ? nil : message.roomName, accountName].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    func intent(for message: NotificationMessage) -> INSendMessageIntent {
        let sender = INPerson(
            personHandle: INPersonHandle(value: opaque(message.sender.rawValue), type: .unknown), nameComponents: nil, displayName: message.senderName,
            image: message.avatar.flatMap(photo).map { INImage(imageData: $0) }, contactIdentifier: nil, customIdentifier: nil)
        let place = place(of: message)
        // iOS shows the line only for a conversation with somebody else in it. One nameless person is enough, and keeps the
        // sender's photo; the members aren't known here.
        let others = place.map { _ in
            [INPerson(personHandle: INPersonHandle(value: opaque("others"), type: .unknown), nameComponents: nil, displayName: "", image: nil,
                      contactIdentifier: nil, customIdentifier: nil)]
        }
        return INSendMessageIntent(
            recipients: others, outgoingMessageType: .outgoingMessageText, content: message.text,
            speakableGroupName: place.map { INSpeakableString(spokenPhrase: $0) }, conversationIdentifier: opaque(room.rawValue),
            serviceName: nil, sender: sender, attachments: nil)
    }

    /// iOS needs stable identifiers, not Matrix IDs. Including the account keeps two accounts in one room apart.
    private func opaque(_ id: String) -> String {
        SHA256.hash(data: Data("\(account.rawValue)|\(id)".utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}
