import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Transcripts of the voice messages in one timeline.
@MainActor @Observable
public final class TimelineTranscriptModel {
    /// What a voice message's bubble shows under its waveform.
    public enum Display: Equatable {
        case nothing
        /// Not transcribed by itself: a button asks for it.
        case offer
        case working
        case gettingLanguage
        case text(VoiceTranscript)
        case noWords
        case failed
    }

    /// Longer transcripts start folded.
    static let foldedLength = 220

    @ObservationIgnored private var coordinator: VoiceTranscriptCoordinator?
    private let room: RoomID?
    private let media: TimelineMediaModel
    /// Rows whose long transcript is shown whole; kept here because the list recycles rows.
    private var unfolded: Set<String> = []
    /// The bubbles on screen for each message: SwiftUI can put up a second one before it takes the first away.
    @ObservationIgnored private var bubbles: [EventID: Set<UUID>] = [:]

    init(room: RoomID?, media: TimelineMediaModel) {
        self.room = room
        self.media = media
    }

    func use(_ coordinator: VoiceTranscriptCoordinator?) { self.coordinator = coordinator }

    var isOn: Bool { coordinator?.isOn == true }

    public func display(for row: TimelineRow) -> Display {
        guard let coordinator, let room, let audio = row.audio, audio.isVoice, coordinator.isOn else { return .nothing }
        let own = row.isOwn ? Self.key(audio).flatMap { coordinator.outgoingState($0, in: room) } : nil
        let state = row.eventID.flatMap { coordinator.state(of: $0, in: room) } ?? own
        // Still being sent: there is nothing to ask for yet, and a failure waits for the message's own audio.
        if row.eventID == nil, state == nil || state == .failed { return .nothing }
        return switch state {
        case .working: .working
        case .gettingLanguage: .gettingLanguage
        case .done(let transcript): .text(transcript)
        case .noWords: .noWords
        case .failed: .failed
        case .unreadable: .nothing
        case nil: isAutomatic(row) ? .nothing : .offer
        }
    }

    /// A recording is being sent from this chat.
    func prepare(_ recording: Data, duration: TimeInterval) async {
        guard let coordinator, let room else { return }
        await coordinator.prepare(recording, duration: duration, in: room)
    }

    /// The words of `row`, when they are known.
    public func transcript(of row: TimelineRow) -> VoiceTranscript? {
        if case .text(let transcript) = display(for: row) { transcript } else { nil }
    }

    /// The bubble came into view: shows the transcript this device has, or makes it.
    func appeared(_ row: TimelineRow, in bubble: UUID) async {
        guard let coordinator, let room, let event = row.eventID, let audio = row.audio, audio.isVoice, !Task.isCancelled else { return }
        bubbles[event, default: []].insert(bubble)
        if row.isOwn, let key = Self.key(audio) { await coordinator.claim(event, audio: key, in: room) }
        await coordinator.load(event, in: room, audio: Self.key(audio))
        guard !Task.isCancelled, isAutomatic(row), coordinator.state(of: event, in: room) == nil else { return }
        transcribe(row)
    }

    func disappeared(_ row: TimelineRow, from bubble: UUID) {
        guard let room, let event = row.eventID, row.audio?.isVoice == true else { return }
        bubbles[event]?.remove(bubble)
        // Another bubble still shows the message, so what it asked for stays asked for.
        guard bubbles[event]?.isEmpty != false else { return }
        bubbles[event] = nil
        coordinator?.withdraw(event, in: room)
    }

    public func transcribe(_ row: TimelineRow) {
        guard let coordinator, let room, let event = row.eventID, let audio = row.audio, audio.isVoice else { return }
        coordinator.transcribe(event, in: room, audio: Self.key(audio)) { [weak media] in
            guard let media else { throw HaloError.cancelled }
            return try await media.downloadAudioToTemp(audio)
        }
    }

    /// Messages of this timeline were deleted: their words go too.
    func noteDeleted(in items: [TimelineItem]) {
        guard let room, let coordinator, coordinator.isOn else { return }
        let deleted = items.compactMap { item -> EventID? in
            guard case .event(let event) = item.content, case .redacted = event.kind, let id = event.eventID,
                  coordinator.state(of: id, in: room) != nil else { return nil }
            return id
        }
        guard !deleted.isEmpty else { return }
        Task { await coordinator.messagesDeleted(Set(deleted), in: room) }
    }

    func isFolded(_ row: TimelineRow, _ transcript: VoiceTranscript) -> Bool {
        transcript.text.count > Self.foldedLength && !unfolded.contains(row.id)
    }

    func toggleFold(_ row: TimelineRow) {
        if unfolded.remove(row.id) == nil { unfolded.insert(row.id) }
    }

    private static func key(_ audio: TimelineRow.Audio) -> VoiceAudioKey? { VoiceAudioKey(size: audio.size, duration: audio.duration) }

    /// A received recording is fetched without a tap only where pictures are too.
    private func isAutomatic(_ row: TimelineRow) -> Bool {
        (row.isOwn || !media.previewsHidden) && (row.audio?.size ?? 0) <= VoiceTranscriptPolicy.automaticSizeLimit
    }
}
