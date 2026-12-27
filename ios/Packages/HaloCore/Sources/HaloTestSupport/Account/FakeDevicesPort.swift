import Foundation
import HaloDomain
import HaloFoundation
import Synchronization

/// In-memory `DevicesPort` for unit tests.
public final class FakeDevicesPort: DevicesPort {
    private struct State {
        var devices: [SessionDevice]
        var canSignOut: Bool
        var expectedPassword: String?
        var error: HaloError?
        var renameError: HaloError?
        var renamedCalls: [(id: String, displayName: String)] = []
        var signedOutCalls: [[String]] = []
    }

    private let state: Mutex<State>

    public init(devices: [SessionDevice] = [], canSignOut: Bool = true, expectedPassword: String? = nil) {
        state = Mutex(State(devices: devices, canSignOut: canSignOut, expectedPassword: expectedPassword))
    }

    public func fail(with error: HaloError?) {
        state.withLock { $0.error = error }
    }

    public func failRename(with error: HaloError?) {
        state.withLock { $0.renameError = error }
    }

    public func setDevices(_ devices: [SessionDevice]) {
        state.withLock { $0.devices = devices }
    }

    public var renamedCalls: [(id: String, displayName: String)] {
        state.withLock { $0.renamedCalls }
    }

    public var signedOutCalls: [[String]] {
        state.withLock { $0.signedOutCalls }
    }

    public func devices() async throws(HaloError) -> [SessionDevice] {
        let (list, error) = state.withLock { ($0.devices, $0.error) }
        if let error { throw error }
        return list
    }

    public func canSignOutOthers() async -> Bool {
        state.withLock { $0.canSignOut }
    }

    public func rename(device id: String, displayName: String) async throws(HaloError) {
        let failure = state.withLock { $0.renameError ?? $0.error }
        if let failure { throw failure }
        let validated = try SessionDevice.validatedDisplayName(displayName)
        let found: Bool = state.withLock { state in
            guard let index = state.devices.firstIndex(where: { $0.id == id }) else { return false }
            let existing = state.devices[index]
            state.devices[index] = SessionDevice(
                id: existing.id,
                displayName: validated,
                lastSeen: existing.lastSeen,
                isCurrent: existing.isCurrent,
                trust: existing.trust
            )
            state.renamedCalls.append((id: id, displayName: validated))
            return true
        }
        guard found else { throw .notFound }
    }

    public func signOut(devices ids: [String], password: String) async throws(HaloError) {
        guard !ids.isEmpty else { return }
        if let failure = state.withLock({ $0.error }) { throw failure }
        let snapshot = state.withLock { ($0.canSignOut, $0.expectedPassword, $0.devices) }
        guard snapshot.0 else { throw .unsupported("SIGN_OUT_OTHERS") }
        guard !snapshot.2.contains(where: { $0.isCurrent && ids.contains($0.id) }) else {
            throw .invalidInput("CURRENT_DEVICE")
        }
        if let expected = snapshot.1, password != expected {
            throw .invalidInput("CURRENT_PASSWORD")
        }
        state.withLock { state in
            state.devices.removeAll { ids.contains($0.id) }
            state.signedOutCalls.append(ids)
        }
    }
}
