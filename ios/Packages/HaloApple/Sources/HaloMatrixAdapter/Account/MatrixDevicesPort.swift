import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK

/// `DevicesPort` over `/_matrix/client/v3/devices` and `/keys/query`. The SDK has no call that lists or renames devices.
public final class MatrixDevicesPort: DevicesPort {
    private let session: MatrixSessionPort
    private let api: ClientServerAPI

    public convenience init(session: MatrixSessionPort) {
        self.init(session: session, api: ClientServerAPI())
    }

    init(session: MatrixSessionPort, api: ClientServerAPI) {
        self.session = session
        self.api = api
    }

    public func devices() async throws(HaloError) -> [SessionDevice] {
        let client = try await session.signedInClient()
        let sdkSession: Session
        do { sdkSession = try client.session() } catch { throw ErrorMapper.map(error) }
        let deviceID = sdkSession.deviceId
        let userID = sdkSession.userId
        let response = try await api.send(.get, .init(client), "devices")
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "DEVICES_HTTP") }
        let initial = try Self.parse(response.data, currentDeviceID: deviceID)

        let ownTrust = Self.mapTrust(client.encryption().verificationState())
        var trustByID: [String: DeviceTrust] = [deviceID: ownTrust]
        if ownTrust == .verified {
            let identity = try? await client.encryption().userIdentity(userId: userID, fallbackToServer: false)  // best-effort: other devices stay unknown when own identity cannot be read
            if identity?.isVerified() == true, let masterKey = identity?.masterKey(), !masterKey.isEmpty {
                let otherIDs = initial.map(\.id).filter { $0 != deviceID }
                if !otherIDs.isEmpty {
                    let keysResponse = try? await api.send(.post, .init(client), "keys/query", body: ["device_keys": [userID: [] as [String]]])  // best-effort: device list still loads when keys/query is unavailable
                    if let keysResponse, keysResponse.status == 200 {
                        let evaluated = CrossSigningTrust.evaluate(
                            keysQueryJSON: keysResponse.data,
                            ownUserID: userID,
                            trustedMasterKey: masterKey,
                            deviceIDs: otherIDs
                        )
                        trustByID.merge(evaluated) { _, new in new }
                    }
                }
            }
        }
        return try Self.parse(response.data, currentDeviceID: deviceID, trustByDeviceID: trustByID)
    }

    public func rename(device id: String, displayName: String) async throws(HaloError) {
        let client = try await session.signedInClient()
        try await Self.rename(device: id, displayName: displayName, api: api, access: .init(client))
    }

    static func rename(device id: String, displayName: String, api: ClientServerAPI, access: ClientServerAPI.Access) async throws(HaloError) {
        guard !id.isEmpty else { throw .invalidInput("DEVICE_ID") }
        let validated = try SessionDevice.validatedDisplayName(displayName)
        let response = try await api.send(.put, access, "devices/\(ClientServerAPI.escape(id))", body: ["display_name": validated])
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "DEVICE_RENAME_HTTP") }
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

    static func mapTrust(_ state: MatrixRustSDK.VerificationState) -> DeviceTrust {
        switch state {
        case .verified: .verified
        case .unverified: .unverified
        case .unknown: .unknown
        }
    }

    /// The `devices` array of the response, this device first, then newest `last_seen_ts` first. IP addresses are not read.
    static func parse(_ data: Data, currentDeviceID: String, trustByDeviceID: [String: DeviceTrust] = [:]) throws(HaloError) -> [SessionDevice] {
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
                isCurrent: device.device_id == currentDeviceID,
                trust: trustByDeviceID[device.device_id] ?? .unknown)
        }
        return devices.sorted { lhs, rhs in
            if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
            return (lhs.lastSeen ?? .distantPast) > (rhs.lastSeen ?? .distantPast)
        }
    }
}
