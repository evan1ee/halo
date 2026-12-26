import Foundation
import Testing
@testable import HaloPlatform

@Suite("Language of a message")
struct SystemMessageTranslationTests {
    @Test("sentences are recognized and a word that could be anything is not")
    func language() {
        let port = SystemMessageTranslation()
        #expect(port.language(of: "Hallo, wollen wir uns am Freitag zum Essen treffen?") == "de")
        #expect(port.language(of: "Dinner on Friday at seven?") == "en")
        #expect(port.language(of: "ok") == nil)
    }

    @Test("a region is the same language, another script isn't")
    func same() {
        func same(_ first: String, _ second: String) -> Bool { SystemMessageTranslation.isSame(.init(identifier: first), .init(identifier: second)) }
        #expect(same("en", "en-GB") && same("zh-Hans", "zh-CN") && same("de", "de-AT"))
        #expect(!same("zh-Hans", "zh-Hant") && !same("de", "en"))
    }
}
