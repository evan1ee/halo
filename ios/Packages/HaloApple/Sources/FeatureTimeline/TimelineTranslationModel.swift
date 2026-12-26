import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Translations the person asked for in one timeline. Kept in memory only: they go with the chat's screen.
@MainActor @Observable
public final class TimelineTranslationModel {
    public struct Environment {
        let port: any MessageTranslationPort
        let target: @MainActor () -> String

        /// - Parameter target: the language to translate into, as a BCP 47 identifier.
        public init(port: any MessageTranslationPort, target: @escaping @MainActor () -> String) {
            self.port = port
            self.target = target
        }
    }

    public enum State: Equatable {
        case working
        case done(MessageTranslation)
        case sameLanguage(String)
        case unsupported(LanguagePair)
        case unknownLanguage
        /// The person said no to the download, or it failed.
        case notDownloaded(LanguagePair)
        case failed
    }

    private struct Entry {
        /// What was translated: an edited message needs a new translation.
        let text: String
        let request: Int
        var state: State
    }

    private struct Waiting {
        let row: String, text: String, languages: LanguagePair, request: Int
    }

    /// Languages iOS should ask the person to download now; `TranslationDownloadModifier` does.
    public private(set) var download: LanguagePair?

    private var entries: [String: Entry] = [:]
    @ObservationIgnored private var waiting: [Waiting] = []
    @ObservationIgnored private var requests = 0
    @ObservationIgnored private var environment: Environment?
    private let transcripts: TimelineTranscriptModel

    init(transcripts: TimelineTranscriptModel) { self.transcripts = transcripts }

    func use(_ environment: Environment?) { self.environment = environment }

    /// The words of `row` that can be translated: its text, or what a voice message says.
    func text(of row: TimelineRow) -> String? {
        let text: String?
        if row.audio != nil {
            text = transcripts.transcript(of: row)?.text
        } else {
            text = row.showsText && !row.isJumboEmoji && row.klipyURL == nil ? row.copyableText : nil
        }
        guard let text, text.contains(where: \.isLetter) else { return nil }
        return text
    }

    public func canTranslate(_ row: TimelineRow) -> Bool { environment != nil && state(of: row) == nil && text(of: row) != nil }

    public func state(of row: TimelineRow) -> State? {
        guard let entry = entries[row.id], entry.text == text(of: row) else { return nil }
        return entry.state
    }

    public func translation(of row: TimelineRow) -> MessageTranslation? {
        if case .done(let translation) = state(of: row) { translation } else { nil }
    }

    public func hide(_ row: TimelineRow) {
        entries[row.id] = nil
        waiting.removeAll { $0.row == row.id }
        nextDownload()
    }

    public func translate(_ row: TimelineRow) {
        guard let environment, let text = text(of: row), state(of: row) != .working else { return }
        requests += 1
        let request = requests
        entries[row.id] = Entry(text: text, request: request, state: .working)
        guard let source = environment.port.language(of: text) else { return set(.unknownLanguage, row.id, request) }
        let languages = LanguagePair(source: source, target: environment.target())
        Task {
            switch await environment.port.availability(languages) {
            case .ready: await make(Waiting(row: row.id, text: text, languages: languages, request: request))
            case .sameLanguage: set(.sameLanguage(source), row.id, request)
            case .unsupported: set(.unsupported(languages), row.id, request)
            case .needsDownload:
                guard entries[row.id]?.request == request else { return }
                waiting.append(Waiting(row: row.id, text: text, languages: languages, request: request))
                nextDownload()
            }
        }
    }

    /// iOS finished with the languages of `download`.
    func downloadEnded(_ languages: LanguagePair, isReady: Bool) async {
        guard download == languages else { return }
        let ready = waiting.filter { $0.languages == languages }
        waiting.removeAll { $0.languages == languages }
        // `nil` first, so that asking for the same languages again is a change.
        download = nil
        for next in ready {
            if isReady { await make(next) } else { set(.notDownloaded(languages), next.row, next.request) }
        }
        nextDownload()
    }

    private func nextDownload() {
        if let download, waiting.contains(where: { $0.languages == download }) { return }
        download = waiting.first?.languages
    }

    private func make(_ next: Waiting) async {
        guard let environment else { return }
        do {
            let text = try await environment.port.translate(next.text, next.languages)
            set(.done(MessageTranslation(languages: next.languages, text: text)), next.row, next.request)
        } catch {
            set(.failed, next.row, next.request)
        }
    }

    /// Nothing for a translation that was hidden or asked for again meanwhile.
    private func set(_ state: State, _ row: String, _ request: Int) {
        guard entries[row]?.request == request else { return }
        entries[row]?.state = state
    }
}
