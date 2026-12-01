import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// In-memory `NotificationKeywordsPort`; keeps what was added, in order, and matches names without regard to case like the server.
public final class FakeNotificationKeywordsPort: NotificationKeywordsPort {
    private struct State {
        var keywords: [String]
        var error: HaloError?
    }
    private let state: Mutex<State>

    public init(keywords: [String] = []) { state = Mutex(State(keywords: keywords)) }

    /// Makes every following call throw (nil: stop failing).
    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }

    public func keywords() async throws(HaloError) -> [String] {
        let (keywords, error) = state.withLock { ($0.keywords, $0.error) }
        if let error { throw error }
        return keywords
    }

    public func add(_ keyword: String) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { state in
            if !state.keywords.contains(where: { $0.caseInsensitiveCompare(keyword) == .orderedSame }) { state.keywords.append(keyword) }
        }
    }

    public func remove(_ keyword: String) async throws(HaloError) {
        if let error = state.withLock({ $0.error }) { throw error }
        state.withLock { $0.keywords.removeAll { $0.caseInsensitiveCompare(keyword) == .orderedSame } }
    }
}
