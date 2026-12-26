import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

@Suite("Scheduled send mapping")
struct ScheduledSendMappingTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func message(id: String?) throws -> ScheduledMessage {
        ScheduledMessage(room: try RoomID("!r:x.org"), text: "Hi", isEncrypted: true, sendAt: now.addingTimeInterval(3_600), requestedAt: now, delayID: id)
    }

    private func event(_ offset: TimeInterval, id: String? = nil) -> [String: Any] {
        var event: [String: Any] = ["type": "m.room.encrypted", "origin_server_ts": NSNumber(value: Int64((now.timeIntervalSince1970 + offset) * 1000))]
        if let id { event["unsigned"] = [MatrixScheduledSendPort.delayIDKey: id] }
        return event
    }

    @Test("a server without the capability, or with zero limits, offers nothing")
    func limits() {
        func parse(_ value: Any?) -> ScheduledSendLimits? {
            MatrixScheduledSendPort.limits(["capabilities": value.map { [MatrixScheduledSendPort.capability: $0] } ?? [:]])
        }
        #expect(parse(nil) == nil && parse(["max_delay_ms": 0, "max_scheduled": 100]) == nil && parse(["max_delay_ms": 60_000]) == nil)
        #expect(parse(["max_delay_ms": 2_592_000_000, "max_scheduled": 100]) == ScheduledSendLimits(maximumDelay: 2_592_000, maximumWaiting: 100))
    }

    @Test("only the server's own answer refuses a message; anything else leaves it open")
    func outcomes() {
        let refused = ClientError.MatrixApi(kind: .forbidden, code: "M_FORBIDDEN", msg: "", details: nil)
        #expect(MatrixScheduledSendPort.outcome(of: refused) == .refused(.forbidden))
        #expect(MatrixScheduledSendPort.outcome(of: ClientError.Generic(msg: "timed out", details: nil)) == .unclear)
    }

    @Test("a message is found by its delay ID; another scheduled message at the same time isn't it")
    func byID() throws {
        let message = try message(id: "d1")
        #expect(MatrixScheduledSendPort.look(for: message, in: [event(4_000), event(3_600, id: "d1")], known: []) == .sent)
        #expect(MatrixScheduledSendPort.look(for: message, in: [event(3_600, id: "d2")], known: []) == nil)
    }

    @Test("without a delay ID the time decides, and messages that are known don't count")
    func byTime() throws {
        let message = try message(id: nil)
        #expect(MatrixScheduledSendPort.look(for: message, in: [event(3_601, id: "d2")], known: []) == .sent)
        #expect(MatrixScheduledSendPort.look(for: message, in: [event(3_601, id: "d2")], known: ["d2"]) == nil)
        #expect(MatrixScheduledSendPort.look(for: message, in: [event(3_601)], known: []) == nil, "an ordinary message")
    }

    @Test("the search ends when a whole page is older than the message, not at one event with a wrong clock")
    func ends() throws {
        let message = try message(id: "d1")
        #expect(MatrixScheduledSendPort.look(for: message, in: [event(500), event(-90_000)], known: []) == nil)
        #expect(MatrixScheduledSendPort.look(for: message, in: [event(-500), event(-90_000)], known: []) == .absent)
        #expect(MatrixScheduledSendPort.look(for: message, in: [], known: []) == nil)
    }
}
