import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// An in-memory `LinkPreviewPort` that records every address it is asked about, so a test can prove that nothing was requested.
public final class FakeLinkPreviewPort: LinkPreviewPort {
    private struct State {
        var previews: [URL: LinkPreview] = [:]
        var requests: [URL] = []
        var error: HaloError?
        var held = false
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    public init() {}

    /// Every address asked about, in order.
    public var requests: [URL] { state.withLock { $0.requests } }

    public func add(_ preview: LinkPreview) { state.withLock { $0.previews[preview.url] = preview } }

    /// Every request fails with `error` until it is set to `nil`.
    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }

    /// Holds requests until `release()`, to test two callers asking for the same address at once.
    public func hold() { state.withLock { $0.held = true } }

    public func release() {
        let waiting = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.held = false
            let all = state.waiting
            state.waiting = []
            return all
        }
        for continuation in waiting { continuation.resume() }
    }

    public func preview(for url: URL) async throws(HaloError) -> LinkPreview? {
        state.withLock { $0.requests.append(url) }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let resumeNow = state.withLock { state -> Bool in
                guard state.held else { return true }
                state.waiting.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
        let (error, preview) = state.withLock { ($0.error, $0.previews[url]) }
        if let error { throw error }
        return preview
    }
}
