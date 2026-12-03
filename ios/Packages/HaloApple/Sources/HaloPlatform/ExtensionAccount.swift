import Foundation
import HaloDomain
import HaloFoundation

/// Which account an extension works for (ADR-0031): the one a push names in `halo_account`, otherwise the active one, and,
/// on an install from before several accounts, whoever the legacy session item holds.
public enum ExtensionAccount {
    /// The account's profile (nil before the app recorded one) and its stored session.
    public struct Resolved: Sendable {
        public let profile: AccountProfile?
        public let session: StoredSession
    }

    /// - Parameter tag: the push's `halo_account` value (`AccountHash` of its user), when it has one.
    public static func resolve(tag: String?, registry: AccountRegistry, keychain: SessionKeychain) -> Resolved? {
        resolve(tag: tag, registry: registry, read: { keychain.read($0) })
    }

    /// `read` gives the stored session of an account, or of whoever the legacy item holds for `nil`.
    static func resolve(tag: String?, registry: AccountRegistry, read: (AccountID?) -> StoredSession?) -> Resolved? {
        if let tag, let profile = registry.profiles.first(where: { AccountHash.of($0.id) == tag }) {
            // A push for an account whose session is gone is not shown as another account's.
            return read(profile.id).map { Resolved(profile: profile, session: $0) }
        }
        if let active = registry.active, let session = read(active.id) {
            return Resolved(profile: active, session: session)
        }
        guard let session = read(nil) else { return nil }
        return Resolved(profile: registry.profile(session.userID), session: session)
    }

    /// Where an account's `halo.sqlite` lives: the shared file, or a folder of its own (ADR-0031). An account the app
    /// hasn't recorded yet is the first one, which uses the shared file.
    public static func databaseDirectory(for profile: AccountProfile?) -> URL {
        let halo = HaloShared.storeDirectory().appendingPathComponent("halo", isDirectory: true)
        guard let profile, profile.database == .own else { return halo }
        return halo.appendingPathComponent(AccountHash.of(profile.id), isDirectory: true)
    }
}
