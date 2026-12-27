import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Manages inspecting and editing a room's `m.room.server_acl` rules with lockout guardrails.
@MainActor @Observable
public final class RoomServerACLModel {
    public enum Content: Equatable {
        case loading
        case loaded(RoomServerACL)
        case failed(String)
    }

    public private(set) var content: Content = .loading
    public var allow: [String] = []
    public var deny: [String] = []
    public var allowIPLiterals = true
    public private(set) var isConfigured = false
    public private(set) var isSaving = false
    public private(set) var error: String?

    public let ownServer: String?
    private let port: any RoomAdminPort
    private let room: RoomID

    public init(port: any RoomAdminPort, room: RoomID, ownServer: String?) {
        self.port = port
        self.room = room
        self.ownServer = ownServer
    }

    public var draft: RoomServerACL {
        RoomServerACL(allow: allow, deny: deny, allowIPLiterals: allowIPLiterals, isConfigured: isConfigured)
    }

    public var validationIssues: [RoomServerACLPolicy.ValidationIssue] {
        RoomServerACLPolicy.validationIssues(for: draft, ownServer: ownServer)
    }

    public var hasChanges: Bool {
        guard case .loaded(let loaded) = content else { return false }
        return allow != loaded.allow || deny != loaded.deny || allowIPLiterals != loaded.allowIPLiterals
    }

    public var canSave: Bool {
        hasChanges && validationIssues.isEmpty && !isSaving
    }

    public func load() async {
        content = .loading
        error = nil
        do throws(HaloError) {
            let acl = try await port.serverACL(in: room)
            allow = acl.allow
            deny = acl.deny
            allowIPLiterals = acl.allowIPLiterals
            isConfigured = acl.isConfigured
            content = .loaded(acl)
        } catch {
            guard !Task.isCancelled else { return }
            content = .failed(HaloErrorCopy.message(for: error, during: .changeServerACL))
        }
    }

    @discardableResult
    public func addAllow(_ raw: String) -> Bool {
        guard let normalized = RoomServerACLPolicy.normalizedPattern(raw) else { return false }
        if !allow.contains(normalized) { allow.append(normalized) }
        return true
    }

    public func removeAllow(_ pattern: String) {
        allow.removeAll { $0 == pattern }
    }

    @discardableResult
    public func addDeny(_ raw: String) -> Bool {
        guard let normalized = RoomServerACLPolicy.normalizedPattern(raw) else { return false }
        if !deny.contains(normalized) { deny.append(normalized) }
        return true
    }

    public func removeDeny(_ pattern: String) {
        deny.removeAll { $0 == pattern }
    }

    @discardableResult
    public func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        error = nil
        defer { isSaving = false }
        let next = RoomServerACL(allow: allow, deny: deny, allowIPLiterals: allowIPLiterals, isConfigured: true)
        do throws(HaloError) {
            try await port.setServerACL(next, in: room)
            isConfigured = true
            content = .loaded(next)
            return true
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: .changeServerACL)
            return false
        }
    }

    public func dismissError() { error = nil }
}
