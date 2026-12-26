import AVFoundation
import Foundation
import HaloDomain
import HaloFoundation
import Speech

/// `SpeechTranscriptionPort` over Apple's on-device speech models. The audio never leaves the device; iOS fetches a language's model
/// from Apple the first time it is needed. It asks for no permission: that is only for `SFSpeechRecognizer`, which can use servers.
public struct SystemSpeechTranscription: SpeechTranscriptionPort {
    private let preferredLanguages: @Sendable () -> [String]

    public init(preferredLanguages: @escaping @Sendable () -> [String] = { Locale.preferredLanguages }) {
        self.preferredLanguages = preferredLanguages
    }

    public func isAvailable() async -> Bool {
        guard SpeechTranscriber.isAvailable else { return false }
        return await !locales().isEmpty
    }

    public func transcribe(_ file: URL, onDownload: @escaping @Sendable () async -> Void) async throws(HaloError) -> VoiceTranscript? {
        guard (try? AVAudioFile(forReading: file)) != nil else { throw .unsupported("AUDIO_FORMAT") }  // best-effort: a check; the error says nothing more
        let installed = Set(await SpeechTranscriber.installedLocales.map { $0.identifier(.bcp47) })
        let locales = await locales()
        // A model that is here already is tried first: a sure answer from it saves fetching another.
        let ready = locales.filter { installed.contains($0.identifier(.bcp47)) }, missing = locales.filter { !installed.contains($0.identifier(.bcp47)) }
        var candidates: [VoiceTranscriptPolicy.Candidate] = [], failure: HaloError?
        for locale in ready + missing {
            do {
                if missing.contains(locale) { await onDownload() }
                let transcriber = SpeechTranscriber(
                    locale: locale, transcriptionOptions: [], reportingOptions: [], attributeOptions: [.audioTimeRange, .transcriptionConfidence])
                try await install(transcriber, among: locales)
                let candidate = try await Self.candidate(file, transcriber: transcriber, language: locale.identifier(.bcp47))
                if VoiceTranscriptPolicy.isCertain(candidate) { return candidate.transcript }
                candidates.append(candidate)
            } catch is CancellationError {
                throw .cancelled
            } catch {
                failure = (error as? HaloError) ?? .internal(code: "TRANSCRIBE")
            }
        }
        if let best = VoiceTranscriptPolicy.best(of: candidates) { return best }
        // "No words" would be a guess while a language couldn't be tried.
        if let failure { throw failure }
        return nil
    }

    /// The person's languages that have a model, in their order, one region each.
    private func locales() async -> [Locale] {
        var result: [Locale] = []
        for identifier in preferredLanguages() where result.count < VoiceTranscriptPolicy.languageLimit {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: identifier)),
                  !result.contains(where: { $0.language.languageCode == locale.language.languageCode }) else { continue }
            result.append(locale)
        }
        return result
    }

    private func install(_ transcriber: SpeechTranscriber, among locales: [Locale]) async throws {
        do {
            // iOS lets an app reserve a few languages: those the person no longer uses make room.
            let wanted = Set(locales.map { $0.identifier(.bcp47) })
            for reserved in await AssetInventory.reservedLocales where !wanted.contains(reserved.identifier(.bcp47)) {
                await AssetInventory.release(reservedLocale: reserved)
            }
            try await AssetInventory.assetInstallationRequest(supporting: [transcriber])?.downloadAndInstall()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw HaloError.network(retryable: true)
        }
    }

    private static func candidate(_ url: URL, transcriber: SpeechTranscriber, language: String) async throws -> VoiceTranscriptPolicy.Candidate {
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        async let heard = collect(transcriber)
        if let end = try await analyzer.analyzeSequence(from: AVAudioFile(forReading: url)) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        let words = try await heard
        let spoken = words.reduce(0) { $0 + $1.duration }
        return VoiceTranscriptPolicy.Candidate(
            transcript: VoiceTranscript(language: language, segments: words.map { .init(text: $0.text, start: $0.start) }),
            confidence: spoken > 0 ? words.reduce(0) { $0 + $1.confidence * $1.duration } / spoken : 0, spoken: spoken)
    }

    private struct Word {
        var text: String, start: TimeInterval, duration: TimeInterval, confidence: Double
    }

    private static func collect(_ transcriber: SpeechTranscriber) async throws -> [Word] {
        var words: [Word] = []
        for try await result in transcriber.results {
            for run in result.text.runs {
                let text = String(result.text[run.range].characters)
                guard let range = run.audioTimeRange else {
                    // A space or a mark between words has no time of its own.
                    if words.isEmpty { continue }
                    words[words.count - 1].text += text
                    continue
                }
                words.append(Word(text: text, start: range.start.seconds, duration: range.duration.seconds, confidence: run.transcriptionConfidence ?? 0))
            }
        }
        return words
    }
}
