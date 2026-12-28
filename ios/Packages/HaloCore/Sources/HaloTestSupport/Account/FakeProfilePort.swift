import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

public final class FakeProfilePort: ProfilePort {
    private struct State {
        var ownName: String
        var profiles: [UserID: UserProfile]
        var ignored: [UserID]
        var error: HaloError?
        var avatar: Data?
        var status: EmojiStatus?
        var emojiStatuses: [UserID: EmojiStatus] = [:]
    }
    private let state: Mutex<State>

    public init(ownName: String = "", profiles: [UserProfile] = [], ignored: [UserID] = []) {
        state = Mutex(State(ownName: ownName, profiles: Dictionary(uniqueKeysWithValues: profiles.map { ($0.userID, $0) }), ignored: ignored))
    }

    public func fail(with error: HaloError?) { state.withLock { $0.error = error } }
    public var storedOwnName: String { state.withLock { $0.ownName } }
    public var ignored: [UserID] { state.withLock { $0.ignored } }

    private func check() throws(HaloError) { if let error = state.withLock({ $0.error }) { throw error } }

    public func ownDisplayName() async throws(HaloError) -> String { try check(); return state.withLock { $0.ownName } }

    public func setOwnDisplayName(_ name: String) async throws(HaloError) { try check(); state.withLock { $0.ownName = name } }

    /// The bytes of the avatar last set; `nil` after removal or when none was set.
    public var storedAvatar: Data? { state.withLock { $0.avatar } }

    public func ownAvatar() async throws(HaloError) -> MediaRef? {
        try check()
        return state.withLock { $0.avatar == nil ? nil : MediaRef(token: "own-avatar") }
    }

    public func setOwnAvatar(mimeType: String, data: Data) async throws(HaloError) { try check(); state.withLock { $0.avatar = data } }

    public func removeOwnAvatar() async throws(HaloError) { try check(); state.withLock { $0.avatar = nil } }

    public func isEmojiStatusSupported() async -> Bool { true }

    public func ownEmojiStatus() async throws(HaloError) -> EmojiStatus? { try check(); return state.withLock { $0.status } }

    public func setOwnEmojiStatus(_ status: EmojiStatus?) async throws(HaloError) { try check(); state.withLock { $0.status = status } }

    /// Another user's status, as their own client would set it.
    public func setStatus(_ status: EmojiStatus?, of user: UserID) { state.withLock { $0.emojiStatuses[user] = status } }

    private let answering = Mutex<(@Sendable () async -> Void)?>(nil)

    /// Runs after the next status is read and before it is returned: a slow answer.
    public func beforeNextStatusAnswer(_ action: @escaping @Sendable () async -> Void) { answering.withLock { $0 = action } }

    public func emojiStatus(of user: UserID) async throws(HaloError) -> EmojiStatus? {
        try check()
        let status = state.withLock { $0.emojiStatuses[user] }
        let action = answering.withLock { action in
            defer { action = nil }
            return action
        }
        await action?()
        return status
    }

    public func profile(of user: UserID) async throws(HaloError) -> UserProfile {
        try check()
        guard let profile = state.withLock({ $0.profiles[user] }) else { throw .notFound }
        return profile
    }

    public func ignoredUsers() async throws(HaloError) -> [UserID] { try check(); return state.withLock { $0.ignored } }

    public func ignore(_ user: UserID) async throws(HaloError) {
        try check()
        state.withLock { if !$0.ignored.contains(user) { $0.ignored.append(user) } }
    }

    public func unignore(_ user: UserID) async throws(HaloError) {
        try check()
        state.withLock { $0.ignored.removeAll { $0 == user } }
    }
}
