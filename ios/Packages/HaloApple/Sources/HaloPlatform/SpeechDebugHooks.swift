#if DEBUG
import Foundation
import HaloDomain
import HaloFoundation

/// Scripted transcripts, compiled into Debug builds only. The simulator has no speech models, so a launch argument says what every
/// voice message says:
///
///     -halo.debug.transcript "Dinner on Friday?"     words 0.4 s apart
///     -halo.debug.transcript ""                      no words
public struct ScriptedSpeechTranscription: SpeechTranscriptionPort {
    public static let argumentKey = "halo.debug.transcript"

    private let words: [Substring]

    /// The scripted port when the launch asks for one, else `nil` (the app uses `SystemSpeechTranscription`).
    public init?(defaults: UserDefaults = .standard) {
        guard let script = defaults.string(forKey: Self.argumentKey) else { return nil }
        words = script.split(separator: " ")
    }

    public func isAvailable() async -> Bool { true }

    public func transcribe(_ file: URL, onDownload: @escaping @Sendable () async -> Void) async throws(HaloError) -> VoiceTranscript? {
        guard !words.isEmpty else { return nil }
        return VoiceTranscript(language: "en-US", segments: words.enumerated().map { .init(text: ($0.offset == 0 ? "" : " ") + $0.element, start: Double($0.offset) * 0.4) })
    }
}
#endif
