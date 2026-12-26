import Foundation
import HaloFoundation

/// Turns a recording into words on this device. Implemented in `HaloPlatform`; faked in `HaloTestSupport`.
public protocol SpeechTranscriptionPort: Sendable {
    /// Whether this device can transcribe one of the person's languages.
    func isAvailable() async -> Bool
    /// - Parameter onDownload: a language has to be fetched first, which can take minutes.
    /// - Returns: `nil` when no words were understood.
    /// - Throws: `.unsupported` for audio that can't be read, `.network` when a language couldn't be fetched.
    func transcribe(_ file: URL, onDownload: @escaping @Sendable () async -> Void) async throws(HaloError) -> VoiceTranscript?
}

/// One account's transcripts, kept so that a chat opens with them. Derived data: losing it costs only time.
/// Implemented by `HaloPersistence`; faked in `HaloTestSupport`.
public protocol VoiceTranscriptPort: Sendable {
    func transcript(for event: EventID, in room: RoomID) async throws(HaloError) -> VoiceTranscript?
    func save(_ transcript: VoiceTranscript, for event: EventID, in room: RoomID, at date: Date) async throws(HaloError)
    func remove(_ events: Set<EventID>, in room: RoomID) async throws(HaloError)
    func removeAll(in room: RoomID) async throws(HaloError)
    func removeAll() async throws(HaloError)
    func removeAll(before date: Date) async throws(HaloError)
}
