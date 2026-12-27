import Foundation
import HaloFoundation

/// Whether a device is trusted by the account's verified cross-signing identity.
public enum DeviceTrust: Sendable, Equatable {
    case verified
    case unverified
    /// Trust could not be established (for example, this device is unverified or key data could not be loaded).
    case unknown
}

/// One of the account's signed-in sessions, as the homeserver lists them.
public struct SessionDevice: Sendable, Equatable, Identifiable {
    public static let maximumDisplayNameLength = 255

    public let id: String
    /// The name the device gave itself at sign-in; `nil` when it has none.
    public let displayName: String?
    /// When the homeserver last heard from the device; `nil` when it never recorded one.
    public let lastSeen: Date?
    public let isCurrent: Bool
    /// Cross-signing verification status for this device. Never guesses `.verified`.
    public let trust: DeviceTrust

    public init(
        id: String,
        displayName: String?,
        lastSeen: Date?,
        isCurrent: Bool,
        trust: DeviceTrust = .unknown
    ) {
        self.id = id
        self.displayName = displayName
        self.lastSeen = lastSeen
        self.isCurrent = isCurrent
        self.trust = trust
    }

    /// Trims surrounding whitespace and rejects empty, overly long, or control-character device names.
    public static func validatedDisplayName(_ raw: String) throws(HaloError) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw .invalidInput("DEVICE_NAME_EMPTY") }
        guard trimmed.count <= maximumDisplayNameLength else { throw .invalidInput("DEVICE_NAME_TOO_LONG") }
        guard !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw .invalidInput("DEVICE_NAME_INVALID")
        }
        return trimmed
    }
}

/// The account's sessions on the homeserver, renaming them, and signing the others out. Signing out needs interactive
/// authentication with the password; an account that signs in through an account page (OIDC) does that there.
public protocol DevicesPort: Sendable {
    /// All sessions of the signed-in account, this device first, then the most recently seen.
    func devices() async throws(HaloError) -> [SessionDevice]
    /// Renames a session on the homeserver (`PUT /devices/{deviceId}`).
    func rename(device id: String, displayName: String) async throws(HaloError)
    /// Whether Halo can sign other sessions out itself (password accounts); `false` when the account page does it.
    func canSignOutOthers() async -> Bool
    /// Signs these sessions out, confirmed with the account password. This device can't be one of them
    /// (`.invalidInput("CURRENT_DEVICE")`); a wrong password is `.invalidInput("CURRENT_PASSWORD")`.
    func signOut(devices: [String], password: String) async throws(HaloError)
}

extension DevicesPort {
    public func rename(device id: String, displayName: String) async throws(HaloError) { throw .unsupported("RENAME_DEVICE") }
    public func canSignOutOthers() async -> Bool { false }
    public func signOut(devices: [String], password: String) async throws(HaloError) { throw .unsupported("SIGN_OUT_OTHERS") }
}
