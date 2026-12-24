import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `DevicesPort` over `GET /_matrix/client/v3/devices`. The SDK has no call that lists devices.
public final class MatrixDevicesPort: DevicesPort {
    private let session: MatrixSessionPort
    private let api: ClientServerAPI

    public init(session: MatrixSessionPort) {
        self.session = session
        self.api = ClientServerAPI()
    }

    public func devices() async throws(HaloError) -> [SessionDevice] {
        let client = try await session.signedInClient()
        let deviceID: String
        do { deviceID = try client.session().deviceId } catch { throw ErrorMapper.map(error) }
        let response = try await api.send(.get, .init(client), "devices")
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "DEVICES_HTTP") }
        return try Self.parse(response.data, currentDeviceID: deviceID)
    }

    public func canSignOutOthers() async -> Bool {
        guard let client = try? await session.signedInClient(), let sdkSession = try? client.session() else { return false }  // best-effort: a read; the caller falls back to a default and nothing changes
        return sdkSession.oauthData == nil
    }

    /// `POST /delete_devices`, proven with the password like a password change.
    public func signOut(devices ids: [String], password: String) async throws(HaloError) {
        guard !ids.isEmpty else { return }
        let client = try await session.signedInClient()
        let sdkSession: Session
        do { sdkSession = try client.session() } catch { throw ErrorMapper.map(error) }
        guard sdkSession.oauthData == nil else { throw .unsupported("SIGN_OUT_OTHERS") }
        guard !ids.contains(sdkSession.deviceId) else { throw .invalidInput("CURRENT_DEVICE") }
        try await api.postWithPassword(.init(client), "delete_devices", body: ["devices": ids], password: password)
    }

    /// The `devices` array of the response, this device first, then newest `last_seen_ts` first. IP addresses are not read.
    static func parse(_ data: Data, currentDeviceID: String) throws(HaloError) -> [SessionDevice] {
        struct Response: Decodable {
            struct Device: Decodable {
                let device_id: String
                let display_name: String?
                let last_seen_ts: Double?
            }
            let devices: [Device]
        }
        let response: Response
        do { response = try JSONDecoder().decode(Response.self, from: data) } catch { throw .internal(code: "DEVICES_DECODE") }
        let devices = response.devices.map { device in
            SessionDevice(
                id: device.device_id,
                displayName: device.display_name.flatMap { $0.isEmpty ? nil : $0 },
                lastSeen: device.last_seen_ts.map { Date(timeIntervalSince1970: $0 / 1000) },
                isCurrent: device.device_id == currentDeviceID)
        }
        return devices.sorted { lhs, rhs in
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
            return (lhs.lastSeen ?? .distantPast) > (rhs.lastSeen ?? .distantPast)
        }
    }
}
