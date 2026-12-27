import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Loads server room version capabilities and runs `POST /rooms/{roomId}/upgrade`.
@MainActor @Observable
public final class RoomUpgradeModel {
    public enum Content: Equatable {
        case loading
        case loaded(capabilities: RoomVersionCapabilities?)
        case failed(String)
    }

    public private(set) var content: Content = .loading
    public private(set) var candidates: [String] = []
    public var selectedVersion: String?
    public private(set) var isUpgrading = false
    public private(set) var error: String?
    public private(set) var upgradedRoomID: RoomID?

    public let currentVersion: String?
    private let port: any RoomAdminPort
    private let room: RoomID

    public init(port: any RoomAdminPort, room: RoomID, currentVersion: String?) {
        self.port = port
        self.room = room
        self.currentVersion = currentVersion
    }

    public var defaultVersion: String? {
        guard case .loaded(let capabilities) = content else { return nil }
        return capabilities?.defaultVersion
    }

    public var hasServerCapabilities: Bool {
        guard case .loaded(let capabilities) = content else { return false }
        return capabilities != nil
    }

    public var canUpgrade: Bool {
        guard case .loaded = content, let target = selectedVersion, !target.isEmpty else { return false }
        return !isUpgrading && target != currentVersion
    }

    public func load() async {
        content = .loading
        error = nil
        do throws(HaloError) {
            let capabilities = try await port.roomVersionCapabilities()
            let available = RoomUpgradePolicy.candidateVersions(current: currentVersion, capabilities: capabilities)
            candidates = available
            selectedVersion = RoomUpgradePolicy.recommendedTarget(current: currentVersion, capabilities: capabilities)
            content = .loaded(capabilities: capabilities)
        } catch {
            guard !Task.isCancelled else { return }
            content = .failed(HaloErrorCopy.message(for: error, during: .upgradeRoom))
        }
    }

    @discardableResult
    public func upgrade() async -> RoomID? {
        guard canUpgrade, let target = selectedVersion else { return nil }
        isUpgrading = true
        error = nil
        defer { isUpgrading = false }
        do throws(HaloError) {
            let replacement = try await port.upgradeRoom(room, to: target)
            upgradedRoomID = replacement
            return replacement
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .upgradeRoom)
            return nil
        }
    }

    public func dismissError() { error = nil }
}
