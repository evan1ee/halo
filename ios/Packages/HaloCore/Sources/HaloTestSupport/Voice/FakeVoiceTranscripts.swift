import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// `VoiceTranscriptPort` in memory.
public final class FakeVoiceTranscripts: VoiceTranscriptPort, Sendable {
    private struct Row {
        let room: RoomID, event: EventID, transcript: VoiceTranscript, audio: VoiceAudioKey?, date: Date
    }

    private let rows = Mutex<[Row]>([])
    private let saving = Mutex<(@Sendable () async -> Void)?>(nil)

    public init() {}

    /// Runs just before the next save is written.
    public func beforeNextSave(_ action: @escaping @Sendable () async -> Void) { saving.withLock { $0 = action } }

    public var count: Int { rows.withLock { $0.count } }

    /// When each was saved.
    public var dates: [Date] { rows.withLock { $0.map(\.date) } }

    public func transcript(for event: EventID, in room: RoomID) async throws(HaloError) -> VoiceTranscript? {
        rows.withLock { $0.first { $0.event == event && $0.room == room }?.transcript }
    }

    public func all() async throws(HaloError) -> [StoredVoiceTranscript] {
        rows.withLock { $0.map { StoredVoiceTranscript(room: $0.room, event: $0.event, transcript: $0.transcript, audio: $0.audio) } }
    }

    public func save(_ transcript: VoiceTranscript, for event: EventID, in room: RoomID, audio: VoiceAudioKey?, at date: Date) async throws(HaloError) {
        let action = saving.withLock { action in
            defer { action = nil }
            return action
        }
        await action?()
        rows.withLock { rows in
            rows.removeAll { $0.event == event && $0.room == room }
            rows.append(Row(room: room, event: event, transcript: transcript, audio: audio, date: date))
        }
    }

    public func setAudio(_ audio: VoiceAudioKey, for event: EventID, in room: RoomID) async throws(HaloError) {
        rows.withLock { rows in
            guard let index = rows.firstIndex(where: { $0.event == event && $0.room == room }) else { return }
            let row = rows[index]
            rows[index] = Row(room: room, event: event, transcript: row.transcript, audio: audio, date: row.date)
        }
    }

    public func remove(_ events: Set<EventID>, in room: RoomID) async throws(HaloError) {
        rows.withLock { $0.removeAll { $0.room == room && events.contains($0.event) } }
    }

    public func removeAll(in room: RoomID) async throws(HaloError) { rows.withLock { $0.removeAll { $0.room == room } } }
    public func removeAll() async throws(HaloError) { rows.withLock { $0 = [] } }
    public func removeAll(before date: Date) async throws(HaloError) { rows.withLock { $0.removeAll { $0.date < date } } }
}

/// `SpeechTranscriptionPort` with scripted answers; `hold()` keeps a call waiting until `release()`.
public final class FakeSpeechTranscription: SpeechTranscriptionPort, Sendable {
    private struct State {
        var available = true
        var answers: [Result<VoiceTranscript?, HaloError>] = []
        var needsDownload = false
        var files: [URL] = []
        var held = false
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    public init(available: Bool = true) { state.withLock { $0.available = available } }

    /// The files it was given, in order.
    public var files: [URL] { state.withLock { $0.files } }

    /// Answers in order; the last one repeats.
    public func answer(_ answers: Result<VoiceTranscript?, HaloError>...) { state.withLock { $0.answers = answers } }
    public func requireDownload() { state.withLock { $0.needsDownload = true } }
    public func hold() { state.withLock { $0.held = true } }

    public func release() {
        let waiting = state.withLock { state in
            state.held = false
            defer { state.waiting = [] }
            return state.waiting
        }
        for continuation in waiting { continuation.resume() }
    }

    public func isAvailable() async -> Bool { state.withLock { $0.available } }

    public func transcribe(_ file: URL, onDownload: @escaping @Sendable () async -> Void) async throws(HaloError) -> VoiceTranscript? {
        let (answer, needsDownload) = state.withLock { state -> (Result<VoiceTranscript?, HaloError>, Bool) in
            state.files.append(file)
            let answer = state.answers.first ?? .success(nil)
            if state.answers.count > 1 { state.answers.removeFirst() }
            return (answer, state.needsDownload)
        }
        if needsDownload { await onDownload() }
        await withCheckedContinuation { continuation in
            let goesOn = state.withLock { state in
                if state.held { state.waiting.append(continuation) }
                return !state.held
            }
            if goesOn { continuation.resume() }
        }
        return try answer.get()
    }
}
