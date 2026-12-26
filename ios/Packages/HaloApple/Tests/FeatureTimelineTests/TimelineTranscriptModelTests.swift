import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@Suite("Transcripts in a chat")
@MainActor
struct TimelineTranscriptModelTests {
    private let port = FakeMediaPort(), store = FakeVoiceTranscripts(), speech = FakeSpeechTranscription(), audio = MediaRef(token: "voice")
    private let words = VoiceTranscript(language: "en-US", segments: [.init(text: " Dinner", start: 0), .init(text: " on", start: 0.4), .init(text: " Friday?", start: 1.25)])

    private func model() async throws -> (TimelineTranscriptModel, TimelineMediaModel, VoiceTranscriptCoordinator) {
        port.add(audio, data: Data([1, 2, 3]))
        speech.answer(.success(words))
        let coordinator = VoiceTranscriptCoordinator(speech: speech, isEnabled: { true })
        await coordinator.attach(store: store)
        let media = TimelineMediaModel(media: MediaLoader(port: port), audioPlayer: AudioPlaybackController(engine: SilentEngine()))
        let model = TimelineTranscriptModel(room: try RoomID("!r:x.org"), media: media)
        model.use(coordinator)
        return (model, media, coordinator)
    }

    private func row(_ event: String? = "$v", own: Bool = false, voice: Bool = true, size: Int = 3) throws -> TimelineRow {
        TimelineRow(id: "1", style: own ? .ownMessage : .message, sender: own ? nil : "Ann", text: "", eventID: try event.map { try EventID($0) },
                    isOwn: own, audio: .init(ref: audio, name: "Voice message.m4a", size: size, duration: 2, isVoice: voice))
    }

    private func until(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<10_000 where !condition() { await Task.yield() }
    }

    @Test("a voice message is transcribed when it comes into view, sent or received, once it is confirmed", arguments: [true, false])
    func automatic(own: Bool) async throws {
        let (model, _, _) = try await model()
        await model.appeared(try row(nil, own: own))
        #expect(model.display(for: try row(nil, own: own)) == .nothing && speech.files.isEmpty, "still sending")
        let sent = try row(own: own)
        await model.appeared(sent)
        await until { model.display(for: sent) == .text(words) }
        #expect(model.display(for: sent) == .text(words) && model.transcript(of: sent)?.text == "Dinner on Friday?")
    }

    @Test("an audio file is not a voice message")
    func audioFile() async throws {
        let (model, _, _) = try await model(), row = try row(voice: false)
        await model.appeared(row)
        #expect(model.display(for: row) == .nothing && speech.files.isEmpty)
    }

    @Test("where previews wait for a tap, so does a received voice message; the person's own does not")
    func hiddenPreviews() async throws {
        let (model, media, _) = try await model(), received = try row(), own = try row("$own", own: true)
        media.previewsHidden = true
        await model.appeared(received)
        #expect(model.display(for: received) == .offer && speech.files.isEmpty)
        await model.appeared(own)
        await until { model.display(for: own) == .text(words) }
        #expect(model.display(for: own) == .text(words))
        model.transcribe(received)
        await until { model.display(for: received) == .text(words) }
        #expect(model.display(for: received) == .text(words))
    }

    @Test("a very large recording waits for a tap")
    func large() async throws {
        let (model, _, _) = try await model(), row = try row(size: VoiceTranscriptPolicy.automaticSizeLimit + 1)
        await model.appeared(row)
        #expect(model.display(for: row) == .offer && speech.files.isEmpty)
    }

    @Test("what a deleted voice message said is forgotten")
    func deleted() async throws {
        let (model, _, coordinator) = try await model(), row = try row(), event = try #require(row.eventID), room = try RoomID("!r:x.org")
        await model.appeared(row)
        await until { store.count == 1 }
        model.noteDeleted(in: [TimelineItem(id: TimelineItemID("1"), content: .event(TimelineEvent(
            eventID: event, sender: try UserID("@ann:x.org"), senderName: "Ann", timestamp: Date(timeIntervalSince1970: 0), isOwn: false, kind: .redacted)))])
        await until { store.count == 0 }
        #expect(store.count == 0 && coordinator.state(of: event, in: room) == nil)
    }

    @Test("a long transcript starts folded and stays as the person left it")
    func folding() async throws {
        let (model, _, _) = try await model(), row = try row()
        let long = VoiceTranscript(language: "en-US", segments: [.init(text: String(repeating: "word ", count: 80), start: 0)])
        #expect(!model.isFolded(row, words) && model.isFolded(row, long))
        model.toggleFold(row)
        #expect(!model.isFolded(row, long))
        model.toggleFold(row)
        #expect(model.isFolded(row, long))
    }

    @Test("a tapped word leads to its place in the recording")
    func links() throws {
        let text = VoiceTranscriptView.linked(words)
        #expect(String(text.characters) == "Dinner on Friday?")
        let starts = text.runs.compactMap { $0.link.flatMap(VoiceTranscriptView.start(of:)) }
        #expect(starts == [0, 0.4, 1.25])
        #expect(VoiceTranscriptView.start(of: try #require(URL(string: "https://x.org"))) == nil)
    }
}

@MainActor
private final class SilentEngine: AudioPlayerEngine {
    var onEvent: (@MainActor (AudioEngineEvent) -> Void)?
    func load(url: URL, isVoice: Bool) throws {}
    func play(rate: Double) throws {}
    func pause() {}
    func setRate(_ rate: Double) {}
    func seek(to seconds: TimeInterval) {}
    func stop() {}
}
