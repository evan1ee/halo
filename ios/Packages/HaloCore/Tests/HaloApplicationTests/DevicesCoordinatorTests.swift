import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import HaloApplication

@Suite("DevicesCoordinator")
struct DevicesCoordinatorTests {
    private func sampleDevices() -> [SessionDevice] {
        [
            SessionDevice(id: "ME", displayName: "This iPhone", lastSeen: Date(timeIntervalSince1970: 2_000), isCurrent: true, trust: .verified),
            SessionDevice(id: "TAB", displayName: "iPad", lastSeen: Date(timeIntervalSince1970: 1_500), isCurrent: false, trust: .unverified),
            SessionDevice(id: "OLD", displayName: nil, lastSeen: nil, isCurrent: false, trust: .unknown),
        ]
    }

    @Test("loads devices preserving trust values")
    func loadDevices() async throws {
        let port = FakeDevicesPort(devices: sampleDevices(), canSignOut: true, expectedPassword: "pw")
        let coordinator = DevicesCoordinator(port: port)
        let list = try await coordinator.devices()
        #expect(list.map(\.id) == ["ME", "TAB", "OLD"])
        #expect(list.map(\.trust) == [.verified, .unverified, .unknown])
        #expect(await coordinator.canSignOutOthers())
    }

    @Test("renames current and other devices after trimming; rejects invalid names before hitting the port")
    func renameDevices() async throws {
        let port = FakeDevicesPort(devices: sampleDevices())
        let coordinator = DevicesCoordinator(port: port)

        try await coordinator.rename(device: "ME", displayName: "  Daily iPhone  ")
        try await coordinator.rename(device: "TAB", displayName: "Desk iPad")
        let updated = try await coordinator.devices()
        #expect(updated[0].displayName == "Daily iPhone" && updated[0].trust == .verified)
        #expect(updated[1].displayName == "Desk iPad" && updated[1].trust == .unverified)
        #expect(port.renamedCalls.count == 2)

        await #expect(throws: HaloError.invalidInput("DEVICE_ID")) { try await coordinator.rename(device: "", displayName: "Valid") }
        await #expect(throws: HaloError.invalidInput("DEVICE_NAME_EMPTY")) { try await coordinator.rename(device: "ME", displayName: "   ") }
        await #expect(throws: HaloError.invalidInput("DEVICE_NAME_TOO_LONG")) {
            try await coordinator.rename(device: "ME", displayName: String(repeating: "x", count: 256))
        }
        #expect(port.renamedCalls.count == 2)

        await #expect(throws: HaloError.notFound) { try await coordinator.rename(device: "MISSING", displayName: "Name") }
        port.failRename(with: .forbidden)
        await #expect(throws: HaloError.forbidden) { try await coordinator.rename(device: "ME", displayName: "Name") }
    }

    @Test("sign-out refuses current device, wrong or empty password, and OIDC accounts")
    func signOut() async throws {
        let port = FakeDevicesPort(devices: sampleDevices(), canSignOut: true, expectedPassword: "secret")
        let coordinator = DevicesCoordinator(port: port)

        try await coordinator.signOut(devices: [], password: "")
        await #expect(throws: HaloError.invalidInput("CURRENT_PASSWORD")) { try await coordinator.signOut(devices: ["TAB"], password: "") }
        await #expect(throws: HaloError.invalidInput("CURRENT_PASSWORD")) { try await coordinator.signOut(devices: ["TAB"], password: "wrong") }
        await #expect(throws: HaloError.invalidInput("CURRENT_DEVICE")) { try await coordinator.signOut(devices: ["ME"], password: "secret") }

        try await coordinator.signOut(devices: ["TAB"], password: "secret")
        #expect(try await coordinator.devices().map(\.id) == ["ME", "OLD"])
        #expect(port.signedOutCalls == [["TAB"]])

        let oidcPort = FakeDevicesPort(devices: sampleDevices(), canSignOut: false)
        let oidcCoordinator = DevicesCoordinator(port: oidcPort)
        #expect(await oidcCoordinator.canSignOutOthers() == false)
        await #expect(throws: HaloError.unsupported("SIGN_OUT_OTHERS")) { try await oidcCoordinator.signOut(devices: ["TAB"], password: "secret") }
    }
}
