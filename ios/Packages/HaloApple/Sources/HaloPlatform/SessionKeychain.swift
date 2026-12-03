import Foundation
import HaloDomain
import HaloFoundation

/// The synchronous session reads and writes the SDK needs inside its cross-process refresh lock (AC-REL-6), for the app and
/// both extensions, following `SessionKeychainRule` (ADR-0031): each account has its own item; the legacy item is read for
/// an install that hasn't migrated yet and kept current for the account it holds (Q-MA-1).
public struct SessionKeychain: Sendable {
    private let keychain: KeychainStore

    public init(keychain: KeychainStore) { self.keychain = keychain }

    /// The account's current session, or `nil`.
    public func read(_ account: AccountID?) -> StoredSession? {
        for item in SessionKeychainRule.readOrder(account: account) {
            guard let data = try? keychain.readSync(item), let session = SessionKeychainRule.decode(data) else { continue }  // best-effort: an unreadable item is the same as none to the SDK
            if SessionKeychainRule.accepts(session, account: account) { return session }
        }
        return nil
    }

    /// Writes a refreshed token pair: the account's own item, and the legacy item when it holds this account.
    public func persistRefreshed(_ session: StoredSession) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        let legacy = (try? keychain.readSync(.session)).flatMap(SessionKeychainRule.decode)  // best-effort: unreadable means not this account's
        let items = SessionKeychainRule.writeItems(
            for: session, mirrorsLegacy: SessionKeychainRule.refreshMirrorsLegacy(holding: legacy, session: session))
        for item in items { try? keychain.writeSync(data, for: item) }  // best-effort, as before: the coordinator reports write failures it sees
    }
}
