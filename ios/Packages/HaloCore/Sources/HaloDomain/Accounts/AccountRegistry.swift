import Foundation
import HaloFoundation

/// One account on this device. No secrets: the session lives in the Keychain (`KeychainItem.accountSession`).
public struct AccountProfile: Sendable, Equatable, Codable, Identifiable {
    /// Where the account's `halo.sqlite` rows live.
    public enum Database: String, Sendable, Codable {
        /// The original `halo/halo.sqlite`, shared with any other account that uses it; rows are keyed by account.
        case shared
        /// `halo/<hash>/halo.sqlite`, the account's own file.
        case own
    }

    public let id: AccountID
    /// The SDK store folder (a random name per sign-in); `nil` until the session has been ready once.
    public var storeID: String?
    public var homeserver: String?
    public var displayName: String?
    public var avatarURL: String?
    public var database: Database
    public var addedAt: Date
    public var lastActiveAt: Date?
    /// The server ended the session (soft logout or revoked); the account and its data stay until the person signs in again
    /// or removes it.
    public var needsSignIn: Bool

    public init(
        id: AccountID, storeID: String? = nil, homeserver: String? = nil, displayName: String? = nil, avatarURL: String? = nil,
        database: Database, addedAt: Date, lastActiveAt: Date? = nil, needsSignIn: Bool = false
    ) {
        self.id = id
        self.storeID = storeID
        self.homeserver = homeserver
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.database = database
        self.addedAt = addedAt
        self.lastActiveAt = lastActiveAt
        self.needsSignIn = needsSignIn
    }
}

/// The accounts on this device and the active one, kept where the app and its extensions can read it
/// (docs/ARCHITECTURE_RATIONALE.md, ADR-0031). Pure: every change is a value operation; `AccountRegistryPort` stores it.
public struct AccountRegistry: Sendable, Equatable, Codable {
    public private(set) var profiles: [AccountProfile]
    public private(set) var activeID: AccountID?

    public init(profiles: [AccountProfile] = [], activeID: AccountID? = nil) {
        self.profiles = profiles
        self.activeID = activeID.flatMap { id in profiles.contains { $0.id == id } ? id : nil } ?? profiles.first?.id
    }

    public var active: AccountProfile? { activeID.flatMap(profile) }
    public var isEmpty: Bool { profiles.isEmpty }

    public func profile(_ id: AccountID) -> AccountProfile? { profiles.first { $0.id == id } }

    /// The database a newly added account uses: the shared file when no other account uses it (the first account, and
    /// every single-account install), else a file of its own.
    public func databaseForNewAccount() -> AccountProfile.Database {
        profiles.contains { $0.database == .shared } ? .own : .shared
    }

    /// Adds the account, or updates what is known about it; the first account becomes the active one.
    public mutating func upsert(_ profile: AccountProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        if activeID == nil { activeID = profile.id }
    }

    /// Changes the known facts of an account that is there; does nothing for one that isn't.
    public mutating func update(_ id: AccountID, _ change: (inout AccountProfile) -> Void) {
        guard let index = profiles.firstIndex(where: { $0.id == id }) else { return }
        change(&profiles[index])
    }

    /// Makes an account that is there the active one.
    public mutating func activate(_ id: AccountID, at date: Date) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        activeID = id
        update(id) { $0.lastActiveAt = date }
    }

    /// Removes the account. When it was the active one, the most recently used of the others becomes active.
    public mutating func remove(_ id: AccountID) {
        profiles.removeAll { $0.id == id }
        guard activeID == id else { return }
        activeID = profiles.max { ($0.lastActiveAt ?? $0.addedAt) < ($1.lastActiveAt ?? $1.addedAt) }?.id
    }

    /// Every account except `id`, for erasing `id` without touching the rest.
    public func others(than id: AccountID?) -> [AccountProfile] { profiles.filter { $0.id != id } }
}

/// Stores the registry (HaloPlatform: the App Group's defaults, readable by the extensions). Reads and writes are small
/// and synchronous; the app is the only writer.
public protocol AccountRegistryPort: Sendable {
    func load() -> AccountRegistry
    func save(_ registry: AccountRegistry)
}
