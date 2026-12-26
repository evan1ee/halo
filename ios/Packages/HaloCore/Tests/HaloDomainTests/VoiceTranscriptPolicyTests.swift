import HaloDomain
import HaloFoundation
import Testing

@Suite("Voice transcript language choice")
struct VoiceTranscriptPolicyTests {
    private func candidate(_ language: String, _ text: String, confidence: Double, spoken: Double) -> VoiceTranscriptPolicy.Candidate {
        .init(transcript: VoiceTranscript(language: language, segments: [.init(text: text, start: 0)]), confidence: confidence, spoken: spoken)
    }

    @Test("the language that understood most of the recording wins")
    func best() {
        let english = candidate("en-US", "Hello", confidence: 0.7, spoken: 1), german = candidate("de-DE", "Hallo, wollen wir uns treffen?", confidence: 0.95, spoken: 5)
        #expect(VoiceTranscriptPolicy.best(of: [english, german])?.language == "de-DE")
        #expect(VoiceTranscriptPolicy.isCertain(german) && !VoiceTranscriptPolicy.isCertain(english))
    }

    @Test("words a model is unsure of are not shown: what an English model makes of German, Spanish and French")
    func unsure() {
        let guesses = [candidate("en-US", "Hello, Wollen wier uns am Freitach", confidence: 0.49, spoken: 5), candidate("en-US", "Hola, los memos", confidence: 0.12, spoken: 5),
                       candidate("en-US", "Bonjour. Sevoir", confidence: 0.19, spoken: 2), candidate("zh-CN", " ", confidence: 1, spoken: 1)]
        #expect(VoiceTranscriptPolicy.best(of: guesses) == nil)
        #expect(VoiceTranscriptPolicy.best(of: []) == nil)
    }

    @Test("a sync's deletions are collected by chat, with the chats that were left")
    func deletions() throws {
        let room = try RoomID("!r:x.org"), other = try RoomID("!o:x.org"), first = try EventID("$1"), second = try EventID("$2")
        let deletions = SearchDeletions(SearchLiveBatch(events: [.removed(room, first), .undecryptable(room, try EventID("$3")), .removed(room, second)], left: [other]))
        #expect(deletions.events == [room: [first, second]] && deletions.left == [other] && !deletions.isEmpty)
        #expect(SearchDeletions(SearchLiveBatch(events: [.undecryptable(room, first)])).isEmpty)
    }
}
