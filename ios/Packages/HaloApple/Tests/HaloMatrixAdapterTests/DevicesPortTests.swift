import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization
import Testing
@testable import HaloMatrixAdapter

@Suite("MatrixDevicesPort")
struct DevicesPortTests {
    private func json(_ text: String) -> Data { Data(text.utf8) }

    private final class MockServer: Sendable {
        let state: Mutex<(answers: [(Int, String)], requests: [URLRequest])>

        init(_ answers: [(Int, String)]) {
            state = Mutex((answers: answers, requests: []))
        }

        var api: ClientServerAPI {
            ClientServerAPI { request in
                let (status, body) = self.state.withLock { state in
                    state.requests.append(request)
                    return state.answers.isEmpty ? (500, "{}") : state.answers.removeFirst()
                }
                guard let url = request.url, let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
                    throw URLError(.badURL)
                }
                return (Data(body.utf8), response)
            }
        }

        var access: ClientServerAPI.Access {
            .init(
                session: {
                    MatrixRustSDK.Session(
                        accessToken: "token", refreshToken: nil, userId: "@ann:hs.example",
                        deviceId: "ME", homeserverUrl: "https://hs.example", oauthData: nil, slidingSyncVersion: .unstable)
                },
                refresh: {}
            )
        }

        var requests: [URLRequest] { state.withLock { $0.requests } }
    }

    @Test("the current device comes first, then the most recently seen; empty names and missing times are tolerated")
    func parsing() throws {
        let data = json("""
        {"devices":[
          {"device_id":"OLD","display_name":"Old phone","last_seen_ts":1000000,"last_seen_ip":"10.0.0.1"},
          {"device_id":"NEW","display_name":"","last_seen_ts":9000000},
          {"device_id":"ME","display_name":"Halo (iPhone)"},
          {"device_id":"NEVER"}
        ]}
        """)
        let devices = try MatrixDevicesPort.parse(data, currentDeviceID: "ME")
        #expect(devices.map(\.id) == ["ME", "NEW", "OLD", "NEVER"])
        #expect(devices[0].isCurrent && !devices[1].isCurrent)
        #expect(devices[1].displayName == nil)
        #expect(devices[2].lastSeen == Date(timeIntervalSince1970: 1000))
        #expect(devices[3].lastSeen == nil)
        #expect(devices.allSatisfy { $0.trust == .unknown })

        let withTrust = try MatrixDevicesPort.parse(
            data,
            currentDeviceID: "ME",
            trustByDeviceID: ["ME": .verified, "NEW": .unverified]
        )
        #expect(withTrust.map(\.trust) == [.verified, .unverified, .unknown, .unknown])
    }

    @Test("a body that isn't a device list is an internal error")
    func malformed() {
        #expect(throws: HaloError.internal(code: "DEVICES_DECODE")) { try MatrixDevicesPort.parse(json("{}"), currentDeviceID: "x") }
    }

    @Test("rename sends PUT with percent-encoded device ID and trimmed display name; maps HTTP errors")
    func rename() async throws {
        let server = MockServer([(200, "{}"), (403, "{}"), (404, "{}"), (500, "{}")])
        try await MatrixDevicesPort.rename(device: "DEV/1", displayName: "  My Phone  ", api: server.api, access: server.access)
        let first = try #require(server.requests.first)
        #expect(first.httpMethod == "PUT")
        #expect(first.url?.absoluteString == "https://hs.example/_matrix/client/v3/devices/DEV%2F1")
        let body = try #require(first.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] })
        #expect(body["display_name"] as? String == "My Phone")

        await #expect(throws: HaloError.forbidden) {
            try await MatrixDevicesPort.rename(device: "DEV/1", displayName: "Name", api: server.api, access: server.access)
        }
        await #expect(throws: HaloError.notFound) {
            try await MatrixDevicesPort.rename(device: "DEV/1", displayName: "Name", api: server.api, access: server.access)
        }
        await #expect(throws: HaloError.network(retryable: true)) {
            try await MatrixDevicesPort.rename(device: "DEV/1", displayName: "Name", api: server.api, access: server.access)
        }

        let countBeforeInvalid = server.requests.count
        await #expect(throws: HaloError.invalidInput("DEVICE_NAME_EMPTY")) {
            try await MatrixDevicesPort.rename(device: "DEV/1", displayName: "   ", api: server.api, access: server.access)
        }
        await #expect(throws: HaloError.invalidInput("DEVICE_NAME_TOO_LONG")) {
            try await MatrixDevicesPort.rename(device: "DEV/1", displayName: String(repeating: "a", count: 256), api: server.api, access: server.access)
        }
        #expect(server.requests.count == countBeforeInvalid)
    }
}
