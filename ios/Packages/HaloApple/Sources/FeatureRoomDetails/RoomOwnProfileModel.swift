import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Manages the signed-in user's own `m.room.member` display name and avatar in one room.
@MainActor @Observable
public final class RoomOwnProfileModel {
    public enum Content: Equatable {
        case loading
        case loaded(RoomOwnProfile)
        case failed(String)
    }

    public private(set) var content: Content = .loading
    public var displayName = ""
    public private(set) var localAvatar: Data?
    public private(set) var isSaving = false
    public private(set) var isResetting = false
    public private(set) var error: String?

    private let port: any RoomPort
    private let room: RoomID
    private let images: (any ImagePreparing)?
    private let media: MediaLoader?
    private let onChanged: (@MainActor () async -> Void)?

    public init(
        port: any RoomPort,
        room: RoomID,
        images: (any ImagePreparing)? = nil,
        media: MediaLoader? = nil,
        onChanged: (@MainActor () async -> Void)? = nil
    ) {
        self.port = port
        self.room = room
        self.images = images
        self.media = media
        self.onChanged = onChanged
    }

    public var hasAvatar: Bool {
        if localAvatar != nil { return true }
        if case .loaded(let profile) = content { return profile.avatar != nil }
        return false
    }

    public var loadedProfile: RoomOwnProfile? {
        guard case .loaded(let profile) = content else { return nil }
        return profile
    }

    public var isBusy: Bool { isSaving || isResetting }

    public var hasNameChange: Bool {
        guard let loaded = loadedProfile else { return false }
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let current = loaded.displayName ?? ""
        return trimmed != current
    }

    public func avatarData(_ ref: MediaRef) async -> Data? {
        guard let media else { return nil }
        return try? await media.thumbnail(ref, width: 128, height: 128)  // best-effort: fallback to initial avatar
    }

    public func load() async {
        content = .loading
        error = nil
        do throws(HaloError) {
            let profile = try await port.ownRoomProfile(in: room)
            displayName = profile.displayName ?? ""
            localAvatar = nil
            content = .loaded(profile)
        } catch {
            guard !Task.isCancelled else { return }
            content = .failed(HaloErrorCopy.message(for: error, during: .changeOwnRoomProfile))
        }
    }

    @discardableResult
    public func saveDisplayName() async -> Bool {
        guard !isBusy, let loaded = loadedProfile else { return false }
        isSaving = true
        error = nil
        defer { isSaving = false }
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = trimmed.isEmpty ? nil : trimmed
        do throws(HaloError) {
            try await port.setOwnRoomDisplayName(normalized, in: room)
            content = .loaded(RoomOwnProfile(displayName: normalized, avatar: loaded.avatar))
            displayName = normalized ?? ""
            await onChanged?()
            return true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .changeOwnRoomProfile)
            return false
        }
    }

    @discardableResult
    public func changeAvatar(data: Data) async -> Bool {
        guard !isBusy, let images, let loaded = loadedProfile else { return false }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do throws(HaloError) {
            let prepared = try images.prepare(data: data, filename: "room-avatar")
            try await port.setOwnRoomAvatar(mimeType: prepared.mimeType, data: prepared.data, in: room)
            localAvatar = prepared.data
            content = .loaded(loaded)
            await onChanged?()
            return true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .changeOwnRoomProfile)
            return false
        }
    }

    @discardableResult
    public func removeAvatar() async -> Bool {
        guard !isBusy, let loaded = loadedProfile else { return false }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do throws(HaloError) {
            try await port.removeOwnRoomAvatar(in: room)
            localAvatar = nil
            content = .loaded(RoomOwnProfile(displayName: loaded.displayName, avatar: nil))
            await onChanged?()
            return true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .changeOwnRoomProfile)
            return false
        }
    }

    @discardableResult
    public func resetToAccountProfile() async -> Bool {
        guard !isBusy else { return false }
        isResetting = true
        error = nil
        defer { isResetting = false }
        do throws(HaloError) {
            try await port.resetOwnRoomProfile(in: room)
            let updated = try await port.ownRoomProfile(in: room)
            localAvatar = nil
            displayName = updated.displayName ?? ""
            content = .loaded(updated)
            await onChanged?()
            return true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .changeOwnRoomProfile)
            return false
        }
    }

    public func dismissError() { error = nil }
}
