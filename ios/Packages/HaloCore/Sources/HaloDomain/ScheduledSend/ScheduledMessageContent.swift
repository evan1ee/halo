import Foundation
import HaloFoundation

/// The `m.room.message` content of a scheduled message. Built here because the SDK takes delayed events as raw JSON only and can't
/// hand out the content it builds itself.
public enum ScheduledMessageContent {
    public static func json(_ message: ScheduledMessage) throws(HaloError) -> String {
        let formatted = MentionFormatter.html(message.text, mentions: message.mentions)
        var users = formatted.users
        // A reply notifies who it answers, as one sent now does.
        if let sender = message.replyToSender, !users.contains(sender) { users.append(sender) }
        var content: [String: Any] = ["msgtype": "m.text", "body": message.text]
        content["m.mentions"] = users.isEmpty ? [:] : ["user_ids": users.map(\.rawValue)]
        if formatted.html != message.text {
            content["format"] = "org.matrix.custom.html"
            content["formatted_body"] = formatted.html
        }
        if let event = message.replyTo { content["m.relates_to"] = ["m.in_reply_to": ["event_id": event.rawValue]] }
        do { return String(decoding: try JSONSerialization.data(withJSONObject: content, options: [.sortedKeys]), as: UTF8.self) } catch {
            throw .internal(code: "SCHEDULED_ENCODE")
        }
    }
}
