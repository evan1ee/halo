import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// In-memory `RoomAdminPort` for one room.
public final class FakeRoomAdminPort: RoomAdminPort {
    private struct State {
        var admin: RoomAdminState
        var error: HaloError?
        var requests: [RoomJoinRequest] = []
        var levels: [(user: UserID, level: Int64, old: Int64)] = []
        var writeError: HaloError?
        var joinRule = RoomJoinRule.inviteOnly
        var joinRules: [RoomJoinRule] = []
        var history = RoomHistoryAccess.everything
        var main: RoomAlias?
        var others: [RoomAlias] = []
        var directoryVisibility = RoomDirectoryVisibility.unlisted
        var directoryVisibilityChanges: [RoomDirectoryVisibility] = []
        var enabledEncryptionRooms: [RoomID] = []
        var followers: [UUID: AsyncStream<[RoomJoinRequest]>.Continuation] = [:]
        var versionCapabilities: RoomVersionCapabilities?
        var upgradeResult: RoomID?
        var recordedUpgrades: [(room: RoomID, version: String)] = []
        var thresholds = RoomPowerLevelThresholds()
        var recordedThresholdUpdates: [(next: RoomPowerLevelThresholds, old: RoomPowerLevelThresholds)] = []
        var serverACL = RoomServerACL.defaultUnconfigured
        var recordedServerACLs: [RoomServerACL] = []
    }
    private let state: Mutex<State>

    public init(_ admin: RoomAdminState = .none) { state = Mutex(State(admin: admin)) }

    /// Makes every following call throw (nil: stop failing).
    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }
    /// Makes only changes throw.
    public func failWrites(with error: HaloError?) { state.withLock { $0.writeError = error } }
    public func setState(_ admin: RoomAdminState) { state.withLock { $0.admin = admin } }

    public func state(of room: RoomID) async -> RoomAdminState { state.withLock { $0.admin } }

    private func checkWrite() throws(HaloError) {
        if let error = state.withLock({ $0.error ?? $0.writeError }) { throw error }
    }

    public var levelChanges: [(user: UserID, level: Int64, old: Int64)] { state.withLock { $0.levels } }

    public func setPowerLevel(_ level: Int64, for user: UserID, replacing old: Int64, in room: RoomID) async throws(HaloError) {
        try checkWrite()
        state.withLock { $0.levels.append((user, level, old)) }
    }

    public var joinRuleChanges: [RoomJoinRule] { state.withLock { $0.joinRules } }
    /// Somebody else's change.
    public func setJoinRule(_ rule: RoomJoinRule) { state.withLock { $0.joinRule = rule } }

    public func joinRule(of room: RoomID) async throws(HaloError) -> RoomJoinRule {
        let (rule, error) = state.withLock { ($0.joinRule, $0.error) }
        if let error { throw error }
        return rule
    }

    public func setJoinRule(_ rule: RoomJoinRule, in room: RoomID) async throws(HaloError) {
        try checkWrite()
        state.withLock {
            $0.joinRule = rule
            $0.joinRules.append(rule)
        }
    }

    public func historyAccess(in room: RoomID) async throws(HaloError) -> RoomHistoryAccess {
        let (history, error) = state.withLock { ($0.history, $0.error) }
        if let error { throw error }
        return history
    }

    public func setHistoryAccess(_ access: RoomHistoryAccess, in room: RoomID) async throws(HaloError) {
        try checkWrite()
        state.withLock { $0.history = access }
    }

    public func addresses(of room: RoomID) async throws(HaloError) -> RoomAddresses {
        let (main, others, error) = state.withLock { ($0.main, $0.others, $0.error) }
        if let error { throw error }
        return RoomAddresses(main: main, others: others)
    }

    public func addAddress(_ alias: RoomAlias, to room: RoomID) async throws(HaloError) {
        try checkWrite()
        state.withLock { if $0.main == nil { $0.main = alias } else { $0.others.append(alias) } }
    }

    public func removeAddress(_ alias: RoomAlias, from room: RoomID) async throws(HaloError) {
        try checkWrite()
        state.withLock {
            if $0.main == alias { $0.main = nil }
            $0.others.removeAll { $0 == alias }
        }
    }

    public func setMainAddress(_ alias: RoomAlias, of room: RoomID) async throws(HaloError) {
        try checkWrite()
        state.withLock {
            $0.others.removeAll { $0 == alias }
            if let old = $0.main { $0.others.insert(old, at: 0) }
            $0.main = alias
        }
    }

    public var enabledEncryptionRooms: [RoomID] { state.withLock { $0.enabledEncryptionRooms } }
    public var directoryVisibilityChanges: [RoomDirectoryVisibility] { state.withLock { $0.directoryVisibilityChanges } }
    public func setDirectoryVisibility(_ visibility: RoomDirectoryVisibility) { state.withLock { $0.directoryVisibility = visibility } }

    public func enableEncryption(in room: RoomID) async throws(HaloError) {
        try checkWrite()
        state.withLock { state in
            state.enabledEncryptionRooms.append(room)
            let old = state.admin
            state.admin = RoomAdminState(
                ownPowerLevel: old.ownPowerLevel,
                canInvite: old.canInvite,
                canRemove: old.canRemove,
                canChangeRoles: old.canChangeRoles,
                canChangeJoinRule: old.canChangeJoinRule,
                canChangeHistory: old.canChangeHistory,
                canChangeAddresses: old.canChangeAddresses,
                canEnableEncryption: false,
                canChangeDirectoryListing: old.canChangeDirectoryListing,
                supportsJoinRequests: old.supportsJoinRequests,
                isEncrypted: true,
                ownServer: old.ownServer,
                usersDefault: old.usersDefault,
                roomVersion: old.roomVersion,
                canUpgradeRoom: old.canUpgradeRoom,
                canChangeServerACL: old.canChangeServerACL
            )
        }
    }

    public func directoryVisibility(of room: RoomID) async throws(HaloError) -> RoomDirectoryVisibility {
        let (visibility, error) = state.withLock { ($0.directoryVisibility, $0.error) }
        if let error { throw error }
        return visibility
    }

    public func setDirectoryVisibility(_ visibility: RoomDirectoryVisibility, in room: RoomID) async throws(HaloError) {
        try checkWrite()
        state.withLock {
            $0.directoryVisibility = visibility
            $0.directoryVisibilityChanges.append(visibility)
        }
    }

    public func setVersionCapabilities(_ capabilities: RoomVersionCapabilities?) {
        state.withLock { $0.versionCapabilities = capabilities }
    }

    public func setUpgradeResult(_ room: RoomID?) {
        state.withLock { $0.upgradeResult = room }
    }

    public var recordedUpgrades: [(room: RoomID, version: String)] {
        state.withLock { $0.recordedUpgrades }
    }

    public func roomVersionCapabilities() async throws(HaloError) -> RoomVersionCapabilities? {
        let (capabilities, error) = state.withLock { ($0.versionCapabilities, $0.error) }
        if let error { throw error }
        return capabilities
    }

    public func upgradeRoom(_ room: RoomID, to newVersion: String) async throws(HaloError) -> RoomID {
        try checkWrite()
        return try state.withLock { state throws(HaloError) in
            let next: RoomID
            if let override = state.upgradeResult {
                next = override
            } else {
                guard let fallback = try? RoomID("!upgraded:example.org") else {
                    throw .internal(code: "FAKE_ROOM_ID")
                }
                next = fallback
            }
            state.recordedUpgrades.append((room, newVersion))
            return next
        }
    }

    public func setThresholds(_ thresholds: RoomPowerLevelThresholds) {
        state.withLock { $0.thresholds = thresholds }
    }

    public var recordedThresholdUpdates: [(next: RoomPowerLevelThresholds, old: RoomPowerLevelThresholds)] {
        state.withLock { $0.recordedThresholdUpdates }
    }

    public func powerLevelThresholds(in room: RoomID) async throws(HaloError) -> RoomPowerLevelThresholds {
        let (thresholds, error) = state.withLock { ($0.thresholds, $0.error) }
        if let error { throw error }
        return thresholds
    }

    public func setPowerLevelThresholds(_ thresholds: RoomPowerLevelThresholds, replacing old: RoomPowerLevelThresholds, in room: RoomID) async throws(HaloError) {
        try checkWrite()
        let own = state.withLock { $0.admin.ownPowerLevel }
        try RoomPowerLevelsPolicy.validate(updating: thresholds, from: old, ownPowerLevel: own)
        try state.withLock { state throws(HaloError) in
            guard state.thresholds == old else { throw .invalidInput("CHANGED_MEANWHILE") }
            state.thresholds = thresholds
            state.recordedThresholdUpdates.append((thresholds, old))
        }
    }

    public func setServerACLValue(_ acl: RoomServerACL) {
        state.withLock { $0.serverACL = acl }
    }

    public var recordedServerACLs: [RoomServerACL] {
        state.withLock { $0.recordedServerACLs }
    }

    public func serverACL(in room: RoomID) async throws(HaloError) -> RoomServerACL {
        let (acl, error) = state.withLock { ($0.serverACL, $0.error) }
        if let error { throw error }
        return acl
    }

    public func setServerACL(_ acl: RoomServerACL, in room: RoomID) async throws(HaloError) {
        try checkWrite()
        let ownServer = state.withLock { $0.admin.ownServer }
        let issues = RoomServerACLPolicy.validationIssues(for: acl, ownServer: ownServer)
        if issues.contains(.emptyAllowList) { throw .invalidInput("ACL_EMPTY_ALLOW") }
        if issues.contains(where: { if case .locksOutOwnServer = $0 { return true }; return false }) {
            throw .invalidInput("ACL_LOCKS_OUT_OWN_SERVER")
        }
        if issues.contains(where: { if case .invalidPattern = $0 { return true }; return false }) {
            throw .invalidInput("ACL_INVALID_PATTERN")
        }
        state.withLock {
            $0.serverACL = RoomServerACL(allow: acl.allow, deny: acl.deny, allowIPLiterals: acl.allowIPLiterals, isConfigured: true)
            $0.recordedServerACLs.append(acl)
        }
    }

    /// What sync reports from now on.
    public func setJoinRequests(_ requests: [RoomJoinRequest]) {
        let followers = state.withLock { state in
            state.requests = requests
            return Array(state.followers.values)
        }
        for follower in followers { follower.yield(requests) }
    }

    /// How many streams of requests are being read.
    public var followerCount: Int { state.withLock { $0.followers.count } }

    /// Ends every stream, so a test can await the reader.
    public func finishJoinRequests() {
        for follower in state.withLock({ Array($0.followers.values) }) { follower.finish() }
    }

    public func joinRequests(in room: RoomID) async throws(HaloError) -> AsyncStream<[RoomJoinRequest]> {
        if let error = state.withLock({ $0.error }) { throw error }
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: [RoomJoinRequest].self)
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.followers.removeValue(forKey: id) }
        }
        let requests = state.withLock { state in
            state.followers[id] = continuation
            return state.requests
        }
        continuation.yield(requests)
        return stream
    }
}
