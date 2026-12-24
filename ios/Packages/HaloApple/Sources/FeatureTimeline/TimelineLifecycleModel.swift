import Foundation
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation

/// Whether the open room can still be used: the banner of an upgraded, left or banned room or a pending request to join, what
/// can be done about it, and whether the room is encrypted.
@MainActor @Observable
public final class TimelineLifecycleModel {
    /// What the model asks of the room. All of it is needed: a missing piece would hide the banner or make its button do nothing.
    public struct Room: Sendable {
        let banner: @Sendable () async -> RoomBannerState?
        let isEncrypted: @Sendable () async -> Bool?
        let leaveAndForget: @Sendable () async throws(HaloError) -> Void
        let forget: @Sendable () async throws(HaloError) -> Void
        let cancelJoinRequest: @Sendable () async throws(HaloError) -> Void

        public init(
            banner: @escaping @Sendable () async -> RoomBannerState?,
            isEncrypted: @escaping @Sendable () async -> Bool?,
            leaveAndForget: @escaping @Sendable () async throws(HaloError) -> Void,
            forget: @escaping @Sendable () async throws(HaloError) -> Void,
            cancelJoinRequest: @escaping @Sendable () async throws(HaloError) -> Void
        ) {
            self.banner = banner
            self.isEncrypted = isEncrypted
            self.leaveAndForget = leaveAndForget
            self.forget = forget
            self.cancelJoinRequest = cancelJoinRequest
        }
    }

    public private(set) var banner: RoomBannerState?
    public private(set) var isWorking = false
    public private(set) var error: String?
    /// The room was left or forgotten here: its screen closes.
    public private(set) var hasClosedRoom = false
    /// `nil` while unknown.
    public private(set) var isEncrypted: Bool?
    private let room: Room?

    /// Without a `room` there is no banner, and encryption stays unknown.
    public init(room: Room? = nil) { self.room = room }

    public func refresh() async {
        guard let room else { return }
        let encrypted = await room.isEncrypted()
        if isEncrypted != encrypted { isEncrypted = encrypted }
        let updated = await room.banner()
        if banner != updated { banner = updated }
    }

    /// Whether the room is encrypted, asked for if it isn't known yet (`nil`: still unknown).
    func isEncryptedNow() async -> Bool? {
        if let isEncrypted { return isEncrypted }
        return await room?.isEncrypted()
    }

    /// Leaves and forgets the room, e.g. one that was upgraded.
    public func leaveAndForget() async { await run(.leaveRoom, room?.leaveAndForget) }
    public func forget() async { await run(.forgetRoom, room?.forget) }
    public func cancelJoinRequest() async { await run(.cancelJoinRequest, room?.cancelJoinRequest) }

    private func run(_ activity: HaloErrorCopy.Activity, _ work: (@Sendable () async throws(HaloError) -> Void)?) async {
        guard let work, !isWorking else { return }
        isWorking = true
        error = nil
        defer { isWorking = false }
        do {
            try await work()
            hasClosedRoom = true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: activity)
        }
    }
}
