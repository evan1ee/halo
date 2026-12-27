import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// `AccountPagePort` with settable addresses; no pages to start with, like an account with a password.
public final class FakeAccountPagePort: AccountPagePort {
    private struct State {
        var addresses: [AccountPage: URL]
        var error: HaloError?
    }
    private let state: Mutex<State>

    public init(_ addresses: [AccountPage: URL] = [:]) { state = Mutex(State(addresses: addresses)) }

    /// Makes every following call throw (nil: stop failing).
    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }
    public func setAddress(_ url: URL?, of page: AccountPage) { state.withLock { $0.addresses[page] = url } }

    public func address(of page: AccountPage) async throws(HaloError) -> URL? {
        let (url, error) = state.withLock { ($0.addresses[page], $0.error) }
        if let error { throw error }
        return url
    }
}
