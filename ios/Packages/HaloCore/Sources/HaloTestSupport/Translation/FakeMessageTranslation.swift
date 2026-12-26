import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// `MessageTranslationPort` with scripted languages; it translates by putting the target language in front.
public final class FakeMessageTranslation: MessageTranslationPort, Sendable {
    private struct State {
        var languages: [String: String] = [:]
        var availability: [String: TranslationAvailability] = [:]
        var error: HaloError?
        var translated: [String] = []
    }

    private let state = Mutex(State())

    public init() {}

    /// The texts it was asked to translate, in order.
    public var translated: [String] { state.withLock { $0.translated } }

    public func set(_ language: String, for text: String) { state.withLock { $0.languages[text] = language } }
    /// Languages are `ready` unless said otherwise.
    public func set(_ availability: TranslationAvailability, from source: String) { state.withLock { $0.availability[source] = availability } }
    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }

    public func language(of text: String) -> String? { state.withLock { $0.languages[text] } }

    public func availability(_ languages: LanguagePair) async -> TranslationAvailability {
        if languages.source == languages.target { return .sameLanguage }
        return state.withLock { $0.availability[languages.source] ?? .ready }
    }

    public func translate(_ text: String, _ languages: LanguagePair) async throws(HaloError) -> String {
        let error = state.withLock { state in
            state.translated.append(text)
            return state.error
        }
        if let error { throw error }
        return "[\(languages.target)] \(text)"
    }
}
