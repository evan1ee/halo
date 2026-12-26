import Foundation
import HaloFoundation

/// Two languages as BCP 47 identifiers.
public struct LanguagePair: Hashable, Sendable {
    public let source: String
    public let target: String

    public init(source: String, target: String) {
        self.source = source
        self.target = target
    }
}

/// What a message says in another language, as this device understood it.
public struct MessageTranslation: Equatable, Sendable {
    public let languages: LanguagePair
    public let text: String

    public init(languages: LanguagePair, text: String) {
        self.languages = languages
        self.text = text
    }
}

public enum TranslationAvailability: Equatable, Sendable {
    case ready
    /// iOS can translate it once the person agreed to download the languages.
    case needsDownload
    case sameLanguage
    case unsupported
}

/// Translates on this device. Implemented in `HaloPlatform`; faked in `HaloTestSupport`.
public protocol MessageTranslationPort: Sendable {
    /// The language `text` is most likely in, or `nil` when that would be a guess.
    func language(of text: String) -> String?
    func availability(_ languages: LanguagePair) async -> TranslationAvailability
    /// Only for languages that are `ready`.
    func translate(_ text: String, _ languages: LanguagePair) async throws(HaloError) -> String
}
