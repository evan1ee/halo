import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `LifeShareSendPort` over the SDK's send queue (ADR-0029). A LifeShare message is an ordinary `m.room.message`, so it goes
/// through the same queue as every message: encrypted in encrypted rooms, kept across restarts, retried while offline, and
/// shown in the room's timeline as a local echo. Its content is sent whole with the queued raw send of Halo's SDK build
/// (ADR-0027), because the typed message API drops a custom msgtype's other fields.
public final class MatrixLifeSharePort: LifeShareSendPort {
    private let session: MatrixSessionPort
    private let identities: any IdentityChangePort

    public init(session: MatrixSessionPort, identities: any IdentityChangePort) {
        self.session = session
        self.identities = identities
    }

    public func send(content: Data, to room: RoomID) async throws(HaloError) {
        guard let object = try? JSONSerialization.jsonObject(with: content) as? [String: Any],
              let msgtype = object["msgtype"] as? String, msgtype.hasPrefix(LifeShareCodec.msgtypePrefix),
              let body = object["body"] as? String
        else { throw .invalidInput("LIFE_CONTENT") }
        let decoded = LifeEventExtractor.map(LifeShareCodec.decode(msgtype: msgtype, content: object))
        guard let decoded else { throw .invalidInput("LIFE_INVALID") }
        try await identities.requireProof(roomIsEncrypted: try await session.room(room).countsAsEncrypted)
        let timeline = try await timeline(of: room)
        // Registered before queueing so the local echo, which can arrive before the call returns, already shows the card.
        LifeEventExtractor.rememberSent(msgtype: msgtype, body: body, content: decoded)
        do {
            _ = try await timeline.sendRawQueued(eventType: "m.room.message", contentJson: String(decoding: content, as: UTF8.self))
        } catch { throw ErrorMapper.map(error) }
    }

    public func sendLocation(_ location: OutgoingLocation, to room: RoomID) async throws(HaloError) {
        try location.validate()
        let timeline = try await timeline(of: room)
        do {
            // The same message as the attachment panel's Location tab (`MatrixTimelineSession.sendLocation`).
            try await timeline.sendLocation(
                body: location.body, geoUri: location.geoURI, description: location.description, zoomLevel: 15,
                assetType: location.isOwnLocation ? .sender : .pin, repliedToEventId: nil)
        } catch { throw ErrorMapper.map(error) }
    }

    /// A timeline of the room with Halo's live configuration; only its send queue is used. The queue belongs to the room,
    /// so the message stays queued after this timeline is released.
    private func timeline(of id: RoomID) async throws(HaloError) -> MatrixRustSDK.Timeline {
        let room = try await session.room(id)
        do { return try await room.timelineWithConfiguration(configuration: MatrixTimelinePort.liveConfiguration()) } catch {
            throw ErrorMapper.map(error)
        }
    }
}
