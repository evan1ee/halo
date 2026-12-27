import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// What the account's voice messages say, for message search. Read from the encrypted transcripts when somebody searches and kept in
/// memory only, so whatever removes a transcript also removes it from search (ADR-0046).
public final class SpokenWords: Sendable {
    private struct Message {
        let room: RoomID
        let event: EventID
        let text: String
        let words: [String]
    }

    private struct State {
        var store: (any VoiceTranscriptPort)?
        var messages: [Message]?
        /// Goes up with every change: what was read before it is out of date.
        var version = 0
    }

    private let state = Mutex(State())

    public init() {}

    /// Searches `store` from now on; `nil` finds nothing.
    func use(_ store: (any VoiceTranscriptPort)?) {
        state.withLock { state in
            state.store = store
            state.messages = nil
            state.version += 1
        }
    }

    /// The stored transcripts aren't what they were.
    func changed() {
        state.withLock { state in
            state.messages = nil
            state.version += 1
        }
    }

    /// The voice messages in which at least one word of `query` is said.
    public func matches(_ query: SearchQuery) async -> [SpokenMatch] {
        let terms = SearchTokeniser.terms(query.text)
        guard !terms.isEmpty, query.filter.kinds.contains(.media) else { return [] }
        return await messages().compactMap { message in
            guard query.room == nil || message.room == query.room else { return nil }
            let rest = terms.filter { !SearchTokeniser.contains($0, in: message.words) }
            guard rest.count < terms.count else { return nil }
            return SpokenMatch(room: message.room, event: message.event, transcript: message.text, rest: SearchTokeniser.matchExpression(rest))
        }
    }

    private func messages() async -> [Message] {
        while !Task.isCancelled {
            let (store, known, version) = state.withLock { ($0.store, $0.messages, $0.version) }
            if let known { return known }
            guard let store, let stored = try? await store.all() else { return [] }  // best-effort: the database can't be read now; the other messages are still found
            let messages = stored.map { item in
                let text = item.transcript.text
                return Message(room: item.room, event: item.event, text: text, words: SearchTokeniser.tokens(text).map(\.text))
            }
            let isCurrent = state.withLock { state in
                guard state.version == version else { return false }
                state.messages = messages
                return true
            }
            if isCurrent { return messages }
        }
        return []
    }
}
