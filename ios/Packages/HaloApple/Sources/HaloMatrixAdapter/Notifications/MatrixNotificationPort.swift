import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `NotificationFetchPort` over the SDK's `NotificationClient` in `MultipleProcesses` mode, for the notification
/// extension. It fetches the event the push points at, decrypts it through the shared crypto store, and maps it to
/// text. It never starts a sync loop.
public final class MatrixNotificationPort: NotificationFetchPort {
    private let session: MatrixSessionPort

    public init(session: MatrixSessionPort) { self.session = session }

    public func fetch(room: RoomID, event: EventID) async throws(HaloError) -> NotificationFetchResult {
        let client = try await session.signedInClient()
        do {
            let notifications = try await client.notificationClient(processSetup: .multipleProcesses)
            let status = try await notifications.getNotification(roomId: room.rawValue, eventId: event.rawValue)
            let mode: NotificationMode
            if case .event(let item) = status {
                let settings = await client.getNotificationSettings()
                if let effective = try? await settings.getRoomNotificationSettings(  // best-effort: a read; the caller falls back to a default and nothing changes
                    roomId: room.rawValue, isEncrypted: item.roomInfo.isEncrypted ?? false, isOneToOne: item.roomInfo.isDirect
                ) {
                    mode = MatrixRoomListPort.mode(effective.mode)
                } else {
                    mode = .allMessages
                }
            } else {
                mode = .allMessages
            }
            return try NotificationMapper.result(status, mode: mode)
        } catch let error as HaloError { throw error } catch { throw ErrorMapper.map(error) }
    }
}

enum NotificationMapper {
    static func result(_ status: NotificationStatus, mode: NotificationMode = .allMessages) throws(HaloError) -> NotificationFetchResult {
        switch status {
        case .event(let item): return result(item, mode: mode)
        case .eventNotFound: throw .notFound
        case .eventFilteredOut, .eventRedacted: return .suppressed
        }
    }

    static func result(_ item: NotificationItem, mode: NotificationMode = .allMessages) -> NotificationFetchResult {
        let sender = item.senderInfo.displayName ?? String(localized: "Someone", bundle: .module)
        switch item.event {
        case .invite(let inviter):
            return .display(NotificationDisplay(
                title: item.roomInfo.displayName,
                body: String(localized: "\(item.senderInfo.displayName ?? inviter) invited you", bundle: .module),
                timestamp: rawEventTimestamp(item.rawEvent),
                mode: mode, isInvite: true))
        case .timeline(let event):
            guard let content = try? event.content() else { return .suppressed }
            guard case .messageLike(let like) = content else { return .suppressed }
            switch like {
            case .roomEncrypted:
                return .encrypted(roomName: item.roomInfo.displayName, timestamp: eventTimestamp(event, rawEvent: item.rawEvent), mode: mode,
                                  message: message(senderID: event.senderId(), item: item, text: ""))
            case .roomMessage(let type, _):
                if isBadgeNotice(type, rawEvent: item.rawEvent), item.hasMention == true {
                    let body = String(localized: "\(sender) awarded you a badge. Open it to accept or decline.", bundle: .module)
                    return .display(stamped(NotificationDisplay(title: item.roomInfo.displayName, body: body), text: body, event: event, item: item, mode: mode))
                }
                let text = Self.text(of: type)
                return .display(stamped(shape(sender: sender, room: item.roomInfo.displayName, isDirect: item.roomInfo.isDirect, text: text), text: text, event: event, item: item, mode: mode))
            case .sticker:
                let text = String(localized: "Sticker", bundle: .module)
                return .display(stamped(shape(sender: sender, room: item.roomInfo.displayName, isDirect: item.roomInfo.isDirect, text: text), text: text, event: event, item: item, mode: mode))
            default:
                return .suppressed
            }
        }
    }

    private static func stamped(_ display: NotificationDisplay, text: String, event: MatrixRustSDK.TimelineEvent, item: NotificationItem, mode: NotificationMode) -> NotificationDisplay {
        NotificationDisplay(
            title: display.title, body: display.body, timestamp: eventTimestamp(event, rawEvent: item.rawEvent),
            isMention: item.hasMention ?? false, mode: mode, message: message(senderID: event.senderId(), item: item, text: text))
    }

    /// The sender on their own; `nil` without a valid sender ID. Without a name the Matrix ID is shown, as in an invitation.
    /// If somebody else in the room has the same name the Matrix ID is added, since the name is all that tells them apart
    /// next to a photo anybody can copy.
    static func message(senderID: String, item: NotificationItem, text: String) -> NotificationMessage? {
        guard let sender = try? UserID(senderID) else { return nil }
        let name = item.senderInfo.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let senderName = name.isEmpty ? sender.rawValue : item.senderInfo.isNameAmbiguous ? "\(name) (\(sender.rawValue))" : name
        return NotificationMessage(
            sender: sender, senderName: senderName,
            avatar: MatrixRoomListPort.avatar(item.senderInfo.avatarUrl), roomName: item.roomInfo.displayName, isDirect: item.roomInfo.isDirect, text: text)
    }

    /// A Halo Badge notice (ADR-0033) the push's raw event shows: an `m.text` carrying the notify key. In an encrypted room the
    /// raw event may be the ciphertext; the notice then shows its plain body, which reads well on its own.
    static func isBadgeNotice(_ type: MessageType, rawEvent: String) -> Bool {
        guard case .text = type else { return false }
        return rawEvent.contains(HaloBadgeEventType.notifyKey)
    }

    /// The event's `origin_server_ts`, from the SDK event or (as a fallback) from `rawEvent` JSON.
    static func eventTimestamp(_ event: MatrixRustSDK.TimelineEvent, rawEvent: String) -> Date? {
        let ms = event.timestamp()
        if ms > 0 { return Date(timeIntervalSince1970: Double(ms) / 1000) }
        return rawEventTimestamp(rawEvent)
    }

    /// Parses `origin_server_ts` (milliseconds since epoch) from a raw Matrix event JSON string.
    static func rawEventTimestamp(_ rawEvent: String) -> Date? {
        guard let data = rawEvent.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ms = (object["origin_server_ts"] as? NSNumber)?.doubleValue, ms > 0 else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
    }

    /// A direct chat shows the sender as the title; a group shows the room as the title and "Sender: text" as the body.
    static func shape(sender: String, room: String, isDirect: Bool, text: String) -> NotificationDisplay {
        isDirect ? NotificationDisplay(title: sender, body: text) : NotificationDisplay(title: room, body: "\(sender): \(text)")
    }

    static func text(of type: MessageType) -> String {
        switch type {
        case .text(let content): KlipyLink.summary(of: content.body) ?? content.body  // a GIF or sticker, not its link
        case .notice(let content): content.body
        case .emote(let content): "* \(content.body)"
        case .image: String(localized: "Image", bundle: .module)
        case .video: String(localized: "Video", bundle: .module)
        case .audio: String(localized: "Audio", bundle: .module)
        case .file: String(localized: "File", bundle: .module)
        case .gallery: String(localized: "Gallery", bundle: .module)
        case .location: String(localized: "Location", bundle: .module)
        case .other(_, let body): body
        }
    }
}
