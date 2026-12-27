import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Manages inspecting and editing granular `m.room.power_levels` thresholds with compare-and-swap protection.
@MainActor @Observable
public final class RoomPowerLevelsModel {
    public enum Content: Equatable {
        case loading
        case loaded(RoomPowerLevelThresholds)
        case failed(String)
    }

    public private(set) var content: Content = .loading
    public var draft = RoomPowerLevelThresholds()
    public private(set) var isSaving = false
    public private(set) var error: String?

    public let ownPowerLevel: RoomPowerLevel
    private let port: any RoomAdminPort
    private let room: RoomID

    public init(port: any RoomAdminPort, room: RoomID, ownPowerLevel: RoomPowerLevel) {
        self.port = port
        self.room = room
        self.ownPowerLevel = ownPowerLevel
    }

    public var loadedThresholds: RoomPowerLevelThresholds? {
        guard case .loaded(let thresholds) = content else { return nil }
        return thresholds
    }

    public var hasChanges: Bool {
        guard let loaded = loadedThresholds else { return false }
        return draft != loaded
    }

    public var canSave: Bool { hasChanges && !isSaving }

    public func canEdit(_ keyPath: WritableKeyPath<RoomPowerLevelThresholds, Int64>) -> Bool {
        guard let loaded = loadedThresholds else { return false }
        return RoomPowerLevelsPolicy.canEdit(current: loaded[keyPath: keyPath], ownPowerLevel: ownPowerLevel)
    }

    public func choices(for keyPath: WritableKeyPath<RoomPowerLevelThresholds, Int64>) -> [Int64] {
        guard let loaded = loadedThresholds else { return [] }
        return RoomPowerLevelsPolicy.selectableLevels(
            current: loaded[keyPath: keyPath],
            usersDefault: loaded.usersDefault,
            ownPowerLevel: ownPowerLevel
        )
    }

    public func load() async {
        content = .loading
        error = nil
        do throws(HaloError) {
            let thresholds = try await port.powerLevelThresholds(in: room)
            draft = thresholds
            content = .loaded(thresholds)
        } catch {
            guard !Task.isCancelled else { return }
            content = .failed(HaloErrorCopy.message(for: error, during: .changePowerLevels))
        }
    }

    @discardableResult
    public func save() async -> Bool {
        guard canSave, let loaded = loadedThresholds else { return false }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do throws(HaloError) {
            try RoomPowerLevelsPolicy.validate(updating: draft, from: loaded, ownPowerLevel: ownPowerLevel)
            try await port.setPowerLevelThresholds(draft, replacing: loaded, in: room)
            content = .loaded(draft)
            return true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .changePowerLevels)
            return false
        }
    }

    public func dismissError() { error = nil }
}
