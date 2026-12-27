import HaloDomain
import HaloFoundation

/// Coordinates loading, renaming, and signing out account sessions through `DevicesPort`.
public actor DevicesCoordinator {
    private let port: any DevicesPort

    public init(port: any DevicesPort) {
        self.port = port
    }

    public func devices() async throws(HaloError) -> [SessionDevice] {
        try await port.devices()
    }

    public func canSignOutOthers() async -> Bool {
        await port.canSignOutOthers()
    }

    public func rename(device id: String, displayName: String) async throws(HaloError) {
        guard !id.isEmpty else { throw .invalidInput("DEVICE_ID") }
        let validated = try SessionDevice.validatedDisplayName(displayName)
        try await port.rename(device: id, displayName: validated)
    }

    public func signOut(devices ids: [String], password: String) async throws(HaloError) {
        guard !ids.isEmpty else { return }
        guard !password.isEmpty else { throw .invalidInput("CURRENT_PASSWORD") }
        try await port.signOut(devices: ids, password: password)
    }
}
