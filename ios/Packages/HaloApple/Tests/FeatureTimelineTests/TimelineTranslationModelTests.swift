import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureTimeline

@Suite("Translations in a chat")
@MainActor
struct TimelineTranslationModelTests {
    private let port = FakeMessageTranslation(), text = "Wollen wir uns treffen?"

    private func model() throws -> TimelineTranslationModel {
        let media = TimelineMediaModel(media: MediaLoader(port: FakeMediaPort()), audioPlayer: AudioPlaybackController())
        let model = TimelineTranslationModel(transcripts: TimelineTranscriptModel(room: try RoomID("!r:x.org"), media: media))
        model.use(.init(port: port, target: { "en" }))
        port.set("de", for: text)
        return model
    }

    private func row(_ text: String, id: String = "1") -> TimelineRow { TimelineRow(id: id, style: .message, sender: "Ann", text: text) }

    private func until(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<10_000 where !condition() { await Task.yield() }
    }

    @Test("a message is translated when asked, can be hidden, and an edit drops the old translation")
    func translates() async throws {
        let model = try model(), row = row(text)
        #expect(model.canTranslate(row) && model.state(of: row) == nil && port.translated.isEmpty, "never by itself")
        model.translate(row)
        #expect(model.state(of: row) == .working && !model.canTranslate(row))
        await until { model.translation(of: row) != nil }
        #expect(model.translation(of: row) == MessageTranslation(languages: .init(source: "de", target: "en"), text: "[en] \(text)"))
        #expect(model.state(of: self.row("Wollen wir uns morgen treffen?")) == nil, "edited")
        model.hide(row)
        #expect(model.state(of: row) == nil && model.canTranslate(row))
    }

    @Test("text without words, and a chat without translation, offer nothing")
    func nothingToTranslate() throws {
        let model = try model()
        #expect(!model.canTranslate(row("12:30 🎉 !!")))
        model.use(nil)
        #expect(!model.canTranslate(row(text)))
    }

    @Test("the same language, an unsupported one, an unclear one and a failure each say so")
    func outcomes() async throws {
        let model = try model(), english = row("Hello", id: "en"), swedish = row("Hej på dig", id: "sv"), unclear = row("ok", id: "?"), german = row(text, id: "de")
        port.set("en", for: english.text)
        port.set("sv", for: swedish.text)
        port.set(.unsupported, from: "sv")
        port.fail(with: .internal(code: "TRANSLATE"))
        for row in [english, swedish, unclear, german] { model.translate(row) }
        await until { model.state(of: german) == .failed && model.state(of: swedish) != .working && model.state(of: english) != .working }
        #expect(model.state(of: english) == .sameLanguage("en"))
        #expect(model.state(of: swedish) == .unsupported(.init(source: "sv", target: "en")))
        #expect(model.state(of: unclear) == .unknownLanguage && model.state(of: german) == .failed)
        port.fail(with: nil)
        model.translate(german)
        await until { model.translation(of: german) != nil }
        #expect(model.translation(of: german) != nil, "tried again")
    }

    @Test("missing languages are downloaded one pair at a time, then every waiting message is translated")
    func downloads() async throws {
        let model = try model(), first = row(text, id: "1"), second = row("Bis Freitag", id: "2"), french = row("À vendredi", id: "3")
        port.set("de", for: second.text)
        port.set("fr", for: french.text)
        port.set(.needsDownload, from: "de")
        port.set(.needsDownload, from: "fr")
        let german = LanguagePair(source: "de", target: "en")
        model.translate(first)
        await until { model.download == german }
        model.translate(second)
        model.translate(french)
        for _ in 0..<200 { await Task.yield() }
        #expect(model.download == german && port.translated.isEmpty)
        await model.downloadEnded(german, isReady: true)
        #expect(model.translation(of: first) != nil && model.translation(of: second) != nil)
        #expect(model.download == LanguagePair(source: "fr", target: "en"))
        await model.downloadEnded(.init(source: "fr", target: "en"), isReady: false)
        #expect(model.state(of: french) == .notDownloaded(.init(source: "fr", target: "en")) && model.download == nil)
        model.translate(french)
        await until { model.download != nil }
        #expect(model.download != nil, "asks again")
        model.hide(french)
        #expect(model.download == nil)
    }

    @Test("a hidden translation doesn't come back when its work ends")
    func hiddenMeanwhile() async throws {
        let model = try model(), row = row(text)
        model.translate(row)
        model.hide(row)
        await until { !port.translated.isEmpty }
        for _ in 0..<200 { await Task.yield() }
        #expect(model.state(of: row) == nil)
    }
}
