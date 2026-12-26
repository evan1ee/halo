import Foundation
import HaloDomain
import HaloFoundation
import NaturalLanguage
@preconcurrency import Translation

/// `MessageTranslationPort` over Apple's on-device translation. The text never leaves the device; iOS asks the person before it
/// downloads a language, which only a view can start (`TranslationDownloadModifier`).
public struct SystemMessageTranslation: MessageTranslationPort {
    /// Below this a short text is as likely to be in some other language.
    private static let minimumConfidence = 0.5

    public init() {}

    public func language(of text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first, best.value >= Self.minimumConfidence else { return nil }
        return best.key.rawValue
    }

    public func availability(_ languages: LanguagePair) async -> TranslationAvailability {
        let source = Locale.Language(identifier: languages.source), target = Locale.Language(identifier: languages.target)
        if Self.isSame(source, target) { return .sameLanguage }
        return switch await LanguageAvailability().status(from: source, to: target) {
        case .installed: .ready
        case .supported: .needsDownload
        case .unsupported: .unsupported
        @unknown default: .unsupported
        }
    }

    public func translate(_ text: String, _ languages: LanguagePair) async throws(HaloError) -> String {
        do {
            let session = TranslationSession(installedSource: Locale.Language(identifier: languages.source), target: Locale.Language(identifier: languages.target))
            return try await session.translate(text).targetText
        } catch is CancellationError {
            throw .cancelled
        } catch {
            throw .internal(code: "TRANSLATE")
        }
    }

    /// Regions don't matter (en-GB, en-US), scripts do (simplified and traditional Chinese).
    static func isSame(_ first: Locale.Language, _ second: Locale.Language) -> Bool {
        let first = Locale.Language(identifier: first.maximalIdentifier), second = Locale.Language(identifier: second.maximalIdentifier)
        return first.languageCode == second.languageCode && first.script == second.script
    }
}

#if DEBUG
/// Scripted translations, compiled into Debug builds only, because the simulator can't translate. `-halo.debug.translation "…"` makes
/// every message German and gives this text as its translation.
public struct ScriptedMessageTranslation: MessageTranslationPort {
    public static let argumentKey = "halo.debug.translation"

    private let answer: String

    public init?(defaults: UserDefaults = .standard) {
        guard let answer = defaults.string(forKey: Self.argumentKey) else { return nil }
        self.answer = answer
    }

    public func language(of text: String) -> String? { "de" }
    public func availability(_ languages: LanguagePair) async -> TranslationAvailability { .ready }
    public func translate(_ text: String, _ languages: LanguagePair) async throws(HaloError) -> String { answer }
}
#endif
