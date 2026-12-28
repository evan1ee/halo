import Foundation

/// The words of a voice message, as this device understood them. Derived from the audio, never sent, and never shown as the
/// sender's own text: it can be wrong.
public struct VoiceTranscript: Sendable, Equatable, Codable {
    /// A word or a few, with the spaces around them as they are written in the language.
    public struct Segment: Sendable, Equatable, Codable {
        public let text: String
        /// Where in the recording it is said, in seconds.
        public let start: TimeInterval

        public init(text: String, start: TimeInterval) {
            self.text = text
            self.start = start
        }
    }

    /// The language it was understood in (BCP 47).
    public let language: String
    public let segments: [Segment]

    public init(language: String, segments: [Segment]) {
        self.language = language
        self.segments = segments
    }

    public var text: String { segments.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// What a voice message is recognised by where its event ID isn't known: before it is sent, and in the chat list.
public struct VoiceAudioKey: Sendable, Equatable {
    public let size: Int
    public let milliseconds: Int

    public init?(size: Int?, duration: TimeInterval?) {
        guard let size, let duration, size > 0, duration > 0, duration.isFinite else { return nil }
        self.size = size
        self.milliseconds = Int((duration * 1000).rounded())
    }

    /// The length on the wire is whole milliseconds, which may be cut off rather than rounded.
    public func matches(_ other: VoiceAudioKey) -> Bool { size == other.size && abs(milliseconds - other.milliseconds) <= 2 }
}

/// Which language a recording was in. Speech models don't say; each hears its own language and returns little, or nonsense it is
/// unsure of, for another one.
public enum VoiceTranscriptPolicy {
    public struct Candidate: Sendable, Equatable {
        public let transcript: VoiceTranscript
        /// How sure the model is of its words, 0…1.
        public let confidence: Double
        /// How many seconds of the recording it found words in.
        public let spoken: TimeInterval

        public init(transcript: VoiceTranscript, confidence: Double, spoken: TimeInterval) {
            self.transcript = transcript
            self.confidence = confidence
            self.spoken = spoken
        }
    }

    /// Below this the words are mostly invented. Measured on Apple's models: 0.98 for the right language, at most 0.49 for a wrong one.
    public static let minimumConfidence = 0.6
    /// From here on no other language is tried.
    public static let certainConfidence = 0.85
    /// How many of the person's languages are tried.
    public static let languageLimit = 3
    /// Longer voice messages than this wait for a tap.
    public static let automaticSizeLimit = 20 * 1024 * 1024
    /// A transcript is made again after this. Bounds how long one can outlive a message deleted where this device never heard of it.
    public static let retention: TimeInterval = 30 * 86_400

    public static func isCertain(_ candidate: Candidate) -> Bool {
        candidate.confidence >= certainConfidence && !candidate.transcript.text.isEmpty
    }

    /// The transcript to show, or `nil` when no language made sense of the recording.
    public static func best(of candidates: [Candidate]) -> VoiceTranscript? {
        candidates
            .filter { $0.confidence >= minimumConfidence && !$0.transcript.text.isEmpty }
            .max { $0.confidence * $0.spoken < $1.confidence * $1.spoken }?
            .transcript
    }
}
