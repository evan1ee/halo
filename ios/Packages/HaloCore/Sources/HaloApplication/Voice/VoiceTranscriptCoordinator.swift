import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// The signed-in account's voice message transcripts: read from the store, or made one at a time as messages come into view.
@MainActor @Observable
public final class VoiceTranscriptCoordinator {
    public enum State: Equatable, Sendable {
        case working
        /// The first message in a language waits for that language to be fetched.
        case gettingLanguage
        case done(VoiceTranscript)
        case noWords
        case failed
        /// This audio can't be read here; trying again wouldn't help.
        case unreadable
    }

    private struct Key: Hashable {
        let room: RoomID
        let event: EventID
    }

    /// Fetches the recording into a directory of its own, which is deleted afterwards.
    public typealias Download = @MainActor () async throws -> URL

    private var states: [Key: State] = [:]
    /// This device can transcribe and there is an account.
    public private(set) var isAvailable = false
    /// Whether transcripts are shown and made at all.
    public var isOn: Bool { isAvailable && isEnabled() }

    /// What the transcripts say, for message search.
    @ObservationIgnored public let spokenWords = SpokenWords()
    /// Told when search may find more or less than before: in this chat, or in any (`nil`). Deletions aren't reported, as the search
    /// index hears of them itself.
    @ObservationIgnored public var onChange: (@MainActor (RoomID?) async -> Void)?

    @ObservationIgnored private var store: (any VoiceTranscriptPort)?
    @ObservationIgnored private var waiting: [(key: Key, download: Download)] = []
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var reading: Set<Key> = []
    /// Goes up with every account change and when transcripts are turned off: what arrives later belongs to nobody.
    @ObservationIgnored private var generation = 0
    private let speech: any SpeechTranscriptionPort
    private let isEnabled: @MainActor () -> Bool
    private let now: @Sendable () -> Date

    public init(speech: any SpeechTranscriptionPort, isEnabled: @escaping @MainActor () -> Bool, now: @escaping @Sendable () -> Date = { Date() }) {
        self.speech = speech
        self.isEnabled = isEnabled
        self.now = now
    }

    public func attach(store: any VoiceTranscriptPort) async {
        detach()
        self.store = store
        let started = generation
        if isEnabled() {
            try? await store.removeAll(before: now().addingTimeInterval(-VoiceTranscriptPolicy.retention))  // best-effort: done again next launch
        } else {
            try? await store.removeAll()  // best-effort: turned off while another account was open
        }
        let available = await speech.isAvailable()
        guard started == generation else { return }
        isAvailable = available
        await searchStore()
    }

    public func detach() {
        reset()
        spokenWords.use(nil)
        store = nil
        isAvailable = false
    }

    public func state(of event: EventID, in room: RoomID) -> State? { isOn ? states[Key(room: room, event: event)] : nil }

    /// Shows the transcript if there is one.
    public func load(_ event: EventID, in room: RoomID) async {
        let key = Key(room: room, event: event)
        guard isOn, let store, states[key] == nil, reading.insert(key).inserted else { return }
        defer { reading.remove(key) }
        let started = generation
        let known = try? await store.transcript(for: event, in: room)  // best-effort: a locked or damaged database; the transcript is made again
        guard started == generation, reading.contains(key), states[key] == nil, let known else { return }
        states[key] = .done(known)
    }

    /// Makes the transcript, after the ones asked for before. Does nothing while it is being made or once it is there.
    public func transcribe(_ event: EventID, in room: RoomID, download: @escaping Download) {
        let key = Key(room: room, event: event)
        guard isOn else { return }
        switch states[key] {
        case nil, .failed, .noWords: break
        case .working, .gettingLanguage, .done, .unreadable: return
        }
        states[key] = .working
        waiting.append((key, download))
        guard worker == nil else { return }
        let started = generation
        worker = Task { [weak self] in
            while let self, self.generation == started, !self.waiting.isEmpty {
                let next = self.waiting.removeFirst()
                await self.make(next.key, download: next.download, started: started)
            }
            guard let self, self.generation == started else { return }
            self.worker = nil
        }
    }

    /// The message left the screen: not worth the work while others wait. One already being made is finished.
    public func withdraw(_ event: EventID, in room: RoomID) {
        let key = Key(room: room, event: event)
        guard let index = waiting.firstIndex(where: { $0.key == key }) else { return }
        waiting.remove(at: index)
        states[key] = nil
    }

    /// Messages were deleted: what they said goes too, also when it is just being transcribed.
    public func messagesDeleted(_ events: Set<EventID>, in room: RoomID) async {
        waiting.removeAll { $0.key.room == room && events.contains($0.key.event) }
        for event in events {
            let key = Key(room: room, event: event)
            states[key] = nil
            reading.remove(key)
        }
        try? await store?.remove(events, in: room)  // best-effort: gone after `retention` at the latest
        spokenWords.changed()
    }

    public func roomLeft(_ room: RoomID) async {
        waiting.removeAll { $0.key.room == room }
        states = states.filter { $0.key.room != room }
        reading = reading.filter { $0.room != room }
        try? await store?.removeAll(in: room)  // best-effort: gone after `retention` at the latest
        spokenWords.changed()
    }

    /// Settings turned transcripts on or off. Off forgets every one of them.
    public func settingChanged() async {
        if !isEnabled() {
            reset()
            spokenWords.use(nil)
            try? await store?.removeAll()  // best-effort: `attach` does it again
        }
        await searchStore()
    }

    private func searchStore() async {
        spokenWords.use(isOn ? store : nil)
        await onChange?(nil)
    }

    private func reset() {
        generation += 1
        worker?.cancel()
        worker = nil
        waiting = []
        reading = []
        states = [:]
    }

    private func make(_ key: Key, download: Download, started: Int) async {
        let result: State
        do {
            let file = try await download()
            defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }  // best-effort: a temporary folder; the system clears the rest
            guard isWanted(key, started) else { return }
            let transcript = try await speech.transcribe(file, onDownload: { [weak self] in await self?.gettingLanguage(key, started) })
            result = transcript.map(State.done) ?? .noWords
        } catch HaloError.unsupported {
            result = .unreadable
        } catch {
            result = .failed
        }
        // Deleted, or turned off, while it was being made.
        guard isWanted(key, started) else { return }
        states[key] = result
        guard case .done(let transcript) = result, let store else { return }
        try? await store.save(transcript, for: key.event, in: key.room, at: now())  // best-effort: made again next time
        // Deleted, or turned off, while it was being saved: the save may have come after the removal.
        if started != generation || states[key] == nil { try? await store.remove([key.event], in: key.room) }  // best-effort: gone after `retention` at the latest
        spokenWords.changed()
        await onChange?(key.room)
    }

    private func gettingLanguage(_ key: Key, _ started: Int) {
        if isWanted(key, started) { states[key] = .gettingLanguage }
    }

    private func isWanted(_ key: Key, _ started: Int) -> Bool {
        guard started == generation else { return false }
        return states[key] == .working || states[key] == .gettingLanguage
    }
}
