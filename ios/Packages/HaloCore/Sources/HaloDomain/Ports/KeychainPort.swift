import Foundation
import HaloFoundation

/// Secrets in the Keychain (docs/security/SECURITY.md §3). Implemented by `HaloPlatform` with
/// `afterFirstUnlockThisDeviceOnly`, non-synchronisable items in the shared access group
/// `<TeamID>.one.mbm.halo.shared` (D63).
public protocol KeychainPort: Sendable {
    /// `nil` if the item doesn't exist; `.storage(.unavailable)` before the first unlock.
    func read(_ item: KeychainItem) async throws(HaloError) -> Data?
    func write(_ data: Data, for item: KeychainItem) async throws(HaloError)
    /// Deleting an item that doesn't exist succeeds.
    func delete(_ item: KeychainItem) async throws(HaloError)
}

/// The Keychain items Halo owns (SECURITY §3). `HaloPlatform` maps them to versioned item names
/// (`session.v1`, `sdk-store-passphrase.v1`, `halo-db-key.v1`, docs/data/MIGRATIONS.md §4) and keys
/// account-scoped items by the account's directory hash (PERSISTENCE §1), never by the raw user ID.
public enum KeychainItem: Sendable, Hashable {
    /// The legacy single-account session item (`session.v1`). Since ADR-0031 it is read once to migrate, and still written
    /// for the active account for one release so an older build stays signed in (Q-MA-1). See `SessionKeychainRule`.
    case session
    /// One account's session (`session.v2.<hash>`, ADR-0031).
    case accountSession(AccountID)
    case sdkStorePassphrase(AccountID)
    case haloDatabaseKey(AccountID)
}

/// Which Keychain items hold an account's session, in one place for the app, the extensions and `SessionCoordinator`
/// (ADR-0031). Each account has `accountSession`; the legacy `session` item is a fallback for an install that hasn't
/// migrated yet, accepted only for the same account, and a mirror of the active account for older builds (Q-MA-1).
public enum SessionKeychainRule {
    /// The items to try, in order. Without a known account only the legacy item can say who is signed in.
    public static func readOrder(account: AccountID?) -> [KeychainItem] {
        guard let account else { return [.session] }
        return [.accountSession(account), .session]
    }

    /// Whether a session read from `item` may be used for `account`: the legacy item may hold another account.
    public static func accepts(_ session: StoredSession, account: AccountID?) -> Bool {
        guard let account else { return true }
        return session.userID == account
    }

    /// The items a new or refreshed session is written to.
    public static func writeItems(for session: StoredSession, mirrorsLegacy: Bool) -> [KeychainItem] {
        mirrorsLegacy ? [.accountSession(session.userID), .session] : [.accountSession(session.userID)]
    }

    /// Whether signing `account` out also deletes the legacy item, given what it holds: only when it is that account's.
    public static func deletesLegacy(holding legacy: StoredSession?, account: AccountID) -> Bool {
        legacy?.userID == account
    }

    /// Whether a token refresh (written by the SDK inside its refresh lock) also goes to the legacy item: when that item is
    /// this account's, so an older build keeps working tokens; never over another account's.
    public static func refreshMirrorsLegacy(holding legacy: StoredSession?, session: StoredSession) -> Bool {
        legacy?.userID == session.userID
    }

    public static func decode(_ data: Data) -> StoredSession? { try? JSONDecoder().decode(StoredSession.self, from: data) }
}
