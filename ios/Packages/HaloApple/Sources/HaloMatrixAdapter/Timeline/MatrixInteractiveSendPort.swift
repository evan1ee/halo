import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `InteractiveSendPort` over the SDK's send queue (ADR-0030): queues an Interactive Message into any room without a timeline
/// of the room being open, with exactly the content `MatrixTimelineSession.sendInteractive` sends. The queue belongs to the room,
/// so the message survives the timeline used here being released, a restart and being offline; encrypted rooms stay encrypted.
public final class MatrixInteractiveSendPort: InteractiveSendPort {
    private let session: MatrixSessionPort
    private let identities: any IdentityChangePort

    public init(session: MatrixSessionPort, identities: any IdentityChangePort) {
        self.session = session
        self.identities = identities
    }

    public func send(_ message: OutgoingInteractive, to room: RoomID) async throws(HaloError) {
        let matrixRoom = try await session.room(room)
        if message.needsProof { try await identities.requireProof(roomIsEncrypted: matrixRoom.countsAsEncrypted) }
        let timeline: MatrixRustSDK.Timeline
        do { timeline = try await matrixRoom.timelineWithConfiguration(configuration: MatrixTimelinePort.liveConfiguration()) } catch {
            throw ErrorMapper.map(error)
        }
        try await InteractiveSend.send(message, on: timeline)
    }
}

/// The one place that turns an `OutgoingInteractive` into Matrix content and queues it, so the wire form of the open timeline and
/// of the collection can't diverge.
enum InteractiveSend {
    static func send(_ message: OutgoingInteractive, on timeline: MatrixRustSDK.Timeline) async throws(HaloError) {
        let object: Any
        do { object = try JSONSerialization.jsonObject(with: message.payload) } catch { throw .invalidInput("INTERACTIVE_ENCODING") }
        var extra: [String: Any] = [InteractiveCodec.contentKey: object]
        if let root = message.relatesTo { extra["m.relates_to"] = ["rel_type": "m.reference", "event_id": root.rawValue] }
        let json: String
        do { json = String(decoding: try JSONSerialization.data(withJSONObject: extra), as: UTF8.self) } catch {
            throw .invalidInput("INTERACTIVE_ENCODING")
        }
        var pendingToken: UInt64?
        do {
            switch message.role {
            case .root, .notifyUpdate:
                if message.role == .root,
                   let envelope = InteractiveCodec.decode(
                       type: "m.room.message",
                       content: ["msgtype": "m.text", "body": message.body, InteractiveCodec.contentKey: object]
                   ) {
                    // Registered before awaiting send so synchronous local echoes render the card on frame 1.
                    pendingToken = InteractiveEventExtractor.rememberSent(body: message.body, envelope: envelope)
                }
                // Plain text (no Markdown), `m.mentions` always present (empty for roots), the Halo object merged in.
                let content = try messageEventContentNew(msgtype: .text(content: TextMessageContent(body: message.body, formatted: nil)))
                    .withMentions(mentions: Mentions(userIds: message.mentions.map(\.rawValue), room: false))
                _ = try await timeline.sendWithExtraContent(msg: content, extraContentJson: json)
            case .update:
                guard message.relatesTo != nil else { throw HaloError.invalidInput("INTERACTIVE_UPDATE_WITHOUT_ROOT") }
                _ = try await timeline.sendRawQueued(eventType: InteractiveCodec.updateEventType, contentJson: json)
            }
        } catch let error as HaloError {
            if let pendingToken { InteractiveEventExtractor.forgetSent(body: message.body, token: pendingToken) }
            throw error
        } catch {
            if let pendingToken { InteractiveEventExtractor.forgetSent(body: message.body, token: pendingToken) }
            throw ErrorMapper.map(error)
        }
    }
}
