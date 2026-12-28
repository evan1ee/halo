import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@MainActor @Suite("Voice message transcripts")
struct VoiceTranscriptCoordinatorTests {
    private final class Switch { var isOn = true }

    private let store = FakeVoiceTranscripts(), speech = FakeSpeechTranscription(), setting = Switch()
    private let words = VoiceTranscript(language: "en-US", segments: [.init(text: "Dinner", start: 0), .init(text: " on Friday?", start: 0.6)])
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func coordinator() async -> VoiceTranscriptCoordinator {
        let now = now, setting = setting
        let coordinator = VoiceTranscriptCoordinator(speech: speech, isEnabled: { setting.isOn }, now: { now })
        await coordinator.attach(store: store)
        return coordinator
    }

    private func room() throws -> RoomID { try RoomID("!r:x.org") }

    /// A recording in a directory of its own, as a download leaves it.
    private func recording() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("halo-voice-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("voice.m4a")
        try Data([1]).write(to: file)
        return file
    }

    private func until(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<10_000 where !condition() { await Task.yield() }
    }

    @Test("a message is transcribed once, kept, and the downloaded recording is deleted")
    func makesOne() async throws {
        let coordinator = await coordinator(), room = try room(), event = try EventID("$v"), file = try recording()
        speech.answer(.success(words))
        speech.hold()
        coordinator.transcribe(event, in: room) { file }
        coordinator.transcribe(event, in: room) { file }
        #expect(coordinator.state(of: event, in: room) == .working)
        await until { !speech.files.isEmpty }
        speech.release()
        await until { store.count == 1 }
        #expect(coordinator.state(of: event, in: room) == .done(words))
        #expect(speech.files == [file] && !FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path))
        #expect(words.text == "Dinner on Friday?")

        let reopened = await self.coordinator()
        await reopened.load(event, in: room)
        #expect(reopened.state(of: event, in: room) == .done(words), "read, not made again")
        #expect(speech.files.count == 1)
    }

    @Test("a transcript kept without its audio gains it when read, and keeps its age")
    func notesAudio() async throws {
        let room = try room(), event = try EventID("$v"), saved = now.addingTimeInterval(-86_400)
        let audio = try #require(VoiceAudioKey(size: 3, duration: 1))
        try await store.save(words, for: event, in: room, audio: nil, at: saved)
        let coordinator = await coordinator()
        #expect(coordinator.words(for: audio, in: room) == nil)
        await coordinator.load(event, in: room, audio: audio)
        #expect(coordinator.words(for: audio, in: room) == words.text)
        #expect(try await store.all().first?.audio == audio)
        #expect(store.dates == [saved])
    }

    @Test("no words, a failure and unreadable audio are told apart, and only the first two can be tried again")
    func outcomes() async throws {
        let coordinator = await coordinator(), room = try room()
        let quiet = try EventID("$quiet"), offline = try EventID("$offline"), odd = try EventID("$odd")
        speech.answer(.success(nil), .failure(.unsupported("AUDIO")), .success(words))
        coordinator.transcribe(quiet, in: room) { try recording() }
        coordinator.transcribe(offline, in: room) { throw HaloError.network(retryable: true) }
        coordinator.transcribe(odd, in: room) { try recording() }
        await until { coordinator.state(of: odd, in: room) == .unreadable }
        #expect(coordinator.state(of: quiet, in: room) == .noWords && coordinator.state(of: offline, in: room) == .failed)
        #expect(store.count == 0)

        coordinator.transcribe(odd, in: room) { try recording() }
        coordinator.transcribe(offline, in: room) { try recording() }
        await until { coordinator.state(of: offline, in: room) == .done(words) }
        #expect(coordinator.state(of: offline, in: room) == .done(words) && coordinator.state(of: odd, in: room) == .unreadable)
    }

    @Test("a recording being sent is transcribed once, and its message takes the words", arguments: [true, false])
    func sent(finishedBeforeTheMessage: Bool) async throws {
        let coordinator = await coordinator(), room = try room(), event = try EventID("$v"), audio = Data([1, 2, 3])
        let key = try #require(VoiceAudioKey(size: 3, duration: 2))
        speech.answer(.success(words))
        speech.hold()
        let preparing = Task { await coordinator.prepare(audio, duration: 2, in: room) }
        await until { !speech.files.isEmpty }
        #expect(coordinator.outgoingState(key, in: room) == .working)
        if finishedBeforeTheMessage {
            speech.release()
            await preparing.value
            #expect(coordinator.outgoingState(key, in: room) == .done(words))
            await coordinator.claim(event, audio: key, in: room)
        } else {
            await coordinator.claim(event, audio: key, in: room)
            #expect(coordinator.state(of: event, in: room) == .working)
            speech.release()
            await preparing.value
        }
        #expect(coordinator.state(of: event, in: room) == .done(words) && coordinator.outgoingState(key, in: room) == nil)
        #expect(coordinator.words(for: key, in: room) == words.text)
        let reopened = await self.coordinator()
        #expect(reopened.words(for: key, in: room) == words.text, "the chat list finds them after a relaunch")
        await reopened.messagesDeleted([event], in: room)
        #expect(reopened.words(for: key, in: room) == nil)
        #expect(speech.files.count == 1 && !FileManager.default.fileExists(atPath: speech.files[0].path))
    }

    @Test("a recording that could not be transcribed leaves its message to try for itself")
    func sentFailed() async throws {
        let coordinator = await coordinator(), room = try room(), event = try EventID("$v")
        speech.answer(.failure(.network(retryable: true)))
        await coordinator.prepare(Data([1]), duration: 2, in: room)
        await coordinator.claim(event, audio: try #require(VoiceAudioKey(size: 1, duration: 2)), in: room)
        #expect(coordinator.state(of: event, in: room) == nil && store.count == 0)
    }

    @Test("while a language is fetched it says so")
    func fetchingLanguage() async throws {
        let coordinator = await coordinator(), room = try room(), event = try EventID("$v")
        speech.answer(.success(words))
        speech.requireDownload()
        speech.hold()
        coordinator.transcribe(event, in: room) { try recording() }
        await until { coordinator.state(of: event, in: room) == .gettingLanguage }
        #expect(coordinator.state(of: event, in: room) == .gettingLanguage)
        speech.release()
        await until { coordinator.state(of: event, in: room) == .done(words) }
        #expect(coordinator.state(of: event, in: room) == .done(words))
    }

    @Test("a message scrolled away before its turn is left out")
    func withdrawn() async throws {
        let coordinator = await coordinator(), room = try room(), first = try EventID("$1"), second = try EventID("$2")
        speech.answer(.success(words))
        speech.hold()
        coordinator.transcribe(first, in: room) { try recording() }
        coordinator.transcribe(second, in: room) { try recording() }
        await until { !speech.files.isEmpty }
        coordinator.withdraw(first, in: room)
        coordinator.withdraw(second, in: room)
        speech.release()
        await until { store.count == 1 }
        #expect(coordinator.state(of: first, in: room) == .done(words), "already being made")
        #expect(coordinator.state(of: second, in: room) == nil && speech.files.count == 1)
    }

    @Test("a deleted message's words go, also when it is deleted while being transcribed")
    func deleted() async throws {
        let coordinator = await coordinator(), room = try room(), kept = try EventID("$kept"), event = try EventID("$v")
        try await store.save(words, for: kept, in: room, audio: nil, at: now)
        await coordinator.load(kept, in: room)
        speech.answer(.success(words))
        speech.hold()
        coordinator.transcribe(event, in: room) { try recording() }
        await until { !speech.files.isEmpty }
        await coordinator.messagesDeleted([kept, event], in: room)
        speech.release()
        for _ in 0..<200 { await Task.yield() }
        #expect(coordinator.state(of: kept, in: room) == nil && coordinator.state(of: event, in: room) == nil && store.count == 0)
    }

    @Test("a message deleted while its transcript is being saved leaves nothing behind")
    func deletedWhileSaving() async throws {
        let coordinator = await coordinator(), room = try room(), event = try EventID("$v"), after = try EventID("$after")
        speech.answer(.success(words))
        store.beforeNextSave { await coordinator.messagesDeleted([event], in: room) }
        coordinator.transcribe(event, in: room) { try recording() }
        coordinator.transcribe(after, in: room) { try recording() }
        await until { coordinator.state(of: after, in: room) == .done(words) }
        #expect(coordinator.state(of: event, in: room) == nil)
        #expect(try await store.transcript(for: event, in: room) == nil)
    }

    @Test("leaving a chat forgets its transcripts and no other chat's")
    func left() async throws {
        let coordinator = await coordinator(), room = try room(), other = try RoomID("!o:x.org"), event = try EventID("$v")
        try await store.save(words, for: event, in: room, audio: nil, at: now)
        try await store.save(words, for: event, in: other, audio: nil, at: now)
        await coordinator.load(event, in: room)
        await coordinator.load(event, in: other)
        await coordinator.roomLeft(room)
        #expect(coordinator.state(of: event, in: room) == nil && coordinator.state(of: event, in: other) == .done(words) && store.count == 1)
    }

    @Test("turning transcripts off forgets all of them, and none is made until they are on again")
    func turnedOff() async throws {
        let coordinator = await coordinator(), room = try room(), event = try EventID("$v")
        try await store.save(words, for: event, in: room, audio: nil, at: now)
        await coordinator.load(event, in: room)
        setting.isOn = false
        await coordinator.settingChanged()
        #expect(!coordinator.isOn && store.count == 0)
        coordinator.transcribe(event, in: room) { try recording() }
        #expect(speech.files.isEmpty)
        setting.isOn = true
        #expect(coordinator.isOn && coordinator.state(of: event, in: room) == nil)
    }

    @Test("a device that can't transcribe offers nothing; old transcripts and another account's are gone")
    func attaching() async throws {
        let room = try room(), old = try EventID("$old"), recent = try EventID("$recent")
        try await store.save(words, for: old, in: room, audio: nil, at: now.addingTimeInterval(-VoiceTranscriptPolicy.retention - 1))
        try await store.save(words, for: recent, in: room, audio: nil, at: now.addingTimeInterval(-60))
        let coordinator = await coordinator()
        #expect(store.count == 1)
        await coordinator.load(recent, in: room)
        await coordinator.attach(store: FakeVoiceTranscripts())
        #expect(coordinator.state(of: recent, in: room) == nil, "another account")
        coordinator.detach()
        #expect(!coordinator.isOn)

        let without = VoiceTranscriptCoordinator(speech: FakeSpeechTranscription(available: false), isEnabled: { true })
        await without.attach(store: store)
        #expect(!without.isOn)
    }

    // MARK: Search (ADR-0046)

    private func found(_ text: String, _ coordinator: VoiceTranscriptCoordinator, room: RoomID? = nil, filter: SearchFilter = .all) async -> [SpokenMatch] {
        await coordinator.spokenWords.matches(SearchQuery(text: text, room: room, filter: filter))
    }

    @Test("search finds a transcript as soon as it is made, by the words' beginnings, and says which words weren't said")
    func searchable() async throws {
        let coordinator = await coordinator(), room = try room(), event = try EventID("$v"), file = try recording()
        var changes: [RoomID?] = []
        coordinator.onChange = { changes.append($0) }
        #expect(await found("dinner", coordinator).isEmpty)
        speech.answer(.success(words))
        coordinator.transcribe(event, in: room) { file }
        await until { !changes.isEmpty }
        #expect(changes == [room])
        #expect(await found("frid dinn", coordinator) == [SpokenMatch(room: room, event: event, transcript: "Dinner on Friday?")])
        #expect(await found("bob dinner", coordinator).map(\.rest) == [SearchTokeniser.matchExpression("bob")])
        for text in ["lunch", "?!"] { #expect(await found(text, coordinator).isEmpty) }
        #expect(await found("dinner", coordinator, room: try RoomID("!other:x.org")).isEmpty)
        #expect(await found("dinner", coordinator, filter: .media).count == 1)
        #expect(await found("dinner", coordinator, filter: .messages).isEmpty)
        let reopened = await self.coordinator()
        #expect(await found("dinner", reopened).count == 1, "also after a restart")
    }

    @Test("what is deleted, left, turned off or signed out is no longer found")
    func unsearchable() async throws {
        let room = try room(), other = try RoomID("!o:x.org"), event = try EventID("$v")
        func fill() async throws {
            for place in [room, other] { try await store.save(words, for: event, in: place, audio: nil, at: now) }
        }
        try await fill()
        let coordinator = await coordinator()
        #expect(await found("dinner", coordinator).count == 2)
        await coordinator.messagesDeleted([event], in: room)
        #expect(await found("dinner", coordinator).map(\.room) == [other])
        await coordinator.roomLeft(other)
        #expect(await found("dinner", coordinator).isEmpty)

        try await fill()
        await coordinator.settingChanged()
        #expect(await found("dinner", coordinator).count == 2)
        setting.isOn = false
        await coordinator.settingChanged()
        #expect(await found("dinner", coordinator).isEmpty)
        setting.isOn = true
        await coordinator.settingChanged()
        #expect(await found("dinner", coordinator).isEmpty, "turning them off forgot them")

        try await fill()
        await coordinator.settingChanged()
        coordinator.detach()
        #expect(await found("dinner", coordinator).isEmpty)
    }

    @Test("a search shows the words of the voice message, and one deleted on the server takes its transcript along")
    func searchResults() async throws {
        let room = try room(), index = FakeSearchIndex(), source = FakeMessageIndexSource()
        let text = try FakeMessageIndexSource.entry(room, 1, "dinner is ready"), voice = try FakeMessageIndexSource.entry(room, 2, "voice.m4a")
        let media = SearchIndexEntry(room: room, event: voice.event, sender: voice.sender, senderName: "Bob", threadRoot: nil, timestamp: voice.timestamp,
                                     content: SearchableContent(kind: .media, body: "voice.m4a"))
        try await index.apply([.live([.message(text), .message(media)])])
        try await store.save(words, for: voice.event, in: room, audio: nil, at: now)
        let coordinator = await coordinator()
        let search = LocalMessageSearch(index: index, source: source, joined: { [room] }, ignored: { [] }, spoken: coordinator.spokenWords, onGone: { messages in
            for message in messages { await coordinator.messagesDeleted([message.event], in: message.room) }
        })
        let local = try await search.searchLocal(SearchQuery(text: "dinner"), after: nil).hits
        #expect(local.map(\.eventID) == [voice.event, text.event] && local.map(\.transcript) == ["Dinner on Friday?", nil])
        #expect(try await search.searchLocal(SearchQuery(text: "bob friday"), after: nil).hits.map(\.eventID) == [voice.event])
        #expect(try await search.searchLocal(SearchQuery(text: "voice"), after: nil).hits.map(\.transcript) == [nil], "found by its file name")
        source.set(.gone, for: voice.event)
        #expect(try await search.search(SearchQuery(text: "dinner"), after: nil).hits.map(\.eventID) == [text.event])
        #expect(store.count == 0)
    }
}
