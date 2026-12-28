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

    /// A recording on its way out, transcribed before its message has an event ID.
    private struct Outgoing {
        let id = UUID()
        let room: RoomID
        /// The message is recognised by the size of its audio: nothing else is known of it on both sides of the upload.
        let size: Int
        var state = State.working
        var event: EventID?
    }

    /// Recordings remembered at most; one that was never sent is pushed out by later ones.
    private static let outgoingLimit = 5

    /// Fetches the recording into a directory of its own, which is deleted afterwards.
    public typealias Download = @MainActor () async throws -> URL

    private var states: [Key: State] = [:]
    private var outgoing: [Outgoing] = []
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
    @ObservationIgnored private var reading: [Key: Task<VoiceTranscript?, Never>] = [:]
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
        guard isOn, let store, states[key] == nil else { return }
        // A second caller waits for the same read: returning early would make a transcript that is already stored.
        let read = reading[key] ?? Task { try? await store.transcript(for: event, in: room) }  // best-effort: a locked or damaged database; the transcript is made again
        reading[key] = read
        let started = generation
        let known = await read.value
        guard started == generation, reading[key] == read else { return }
        reading[key] = nil
        if states[key] == nil, let known { states[key] = .done(known) }
    }

    /// Transcribes a recording as it is sent, so that its words are there with the message.
    public func prepare(_ recording: Data, in room: RoomID) async {
        guard isOn else { return }
        let entry = Outgoing(room: room, size: recording.count)
        outgoing.append(entry)
        if outgoing.count > Self.outgoingLimit { outgoing.removeFirst() }
        let started = generation
        let result: State
        do {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-audio-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }  // best-effort: a temporary folder; the system clears the rest
            let file = directory.appendingPathComponent("recording.m4a")
            try recording.write(to: file)
            let transcript = try await speech.transcribe(file, onDownload: { [weak self] in await self?.gettingLanguage(entry.id) })
            result = transcript.map(State.done) ?? .noWords
        } catch {
            result = .failed
        }
        guard started == generation, let index = outgoing.firstIndex(where: { $0.id == entry.id }) else { return }
        outgoing[index].state = result
        if let event = outgoing[index].event { await settle(index, as: Key(room: room, event: event), started: started) }
    }

    /// What is known of a recording being sent whose message has no event ID, or none that was claimed yet.
    public func outgoingState(size: Int, in room: RoomID) -> State? {
        isOn ? outgoing.first { $0.room == room && $0.size == size && $0.event == nil }?.state : nil
    }

    /// The message of a prepared recording has its event ID: the transcript, made or in the making, is that message's.
    public func claim(_ event: EventID, size: Int, in room: RoomID) async {
        let key = Key(room: room, event: event)
        guard isOn, states[key] == nil, let index = outgoing.firstIndex(where: { $0.room == room && $0.size == size && $0.event == nil }) else { return }
        outgoing[index].event = event
        states[key] = outgoing[index].state
        if outgoing[index].state != .working && outgoing[index].state != .gettingLanguage { await settle(index, as: key, started: generation) }
    }

    /// A claimed recording is finished. A failure is dropped, so the message is tried again from its own audio.
    private func settle(_ index: Int, as key: Key, started: Int) async {
        let result = outgoing.remove(at: index).state
        // Deleted while it was being made.
        guard states[key] != nil else { return }
        states[key] = result == .failed ? nil : result
        if case .done(let transcript) = result { await keep(transcript, for: key, started: started) }
    }

    private func gettingLanguage(_ id: UUID) {
        guard let index = outgoing.firstIndex(where: { $0.id == id }) else { return }
        outgoing[index].state = .gettingLanguage
        if let event = outgoing[index].event { states[Key(room: outgoing[index].room, event: event)] = .gettingLanguage }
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
            reading[key] = nil
        }
        try? await store?.remove(events, in: room)  // best-effort: gone after `retention` at the latest
        spokenWords.changed()
    }

    public func roomLeft(_ room: RoomID) async {
        waiting.removeAll { $0.key.room == room }
        states = states.filter { $0.key.room != room }
        reading = reading.filter { $0.key.room != room }
        outgoing.removeAll { $0.room == room }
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
        reading = [:]
        states = [:]
        outgoing = []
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
        if case .done(let transcript) = result { await keep(transcript, for: key, started: started) }
    }

    private func keep(_ transcript: VoiceTranscript, for key: Key, started: Int) async {
        guard let store else { return }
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
