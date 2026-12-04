import Foundation
import HaloDomain
import Testing
@testable import HaloMatrixAdapter

@Suite("MatrixPushPort payload")
struct PushPayloadTests {
    private func object(_ tag: String?) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(MatrixPushPort.defaultPayload(accountTag: tag).utf8)) as? [String: Any])
    }

    @Test("the default payload asks for the extension, is generic, and never carries a badge (ADR-0015)")
    func payload() throws {
        let aps = try #require(try object("0123456789abcdef")["aps"] as? [String: Any])
        #expect(aps["mutable-content"] as? Int == 1)
        #expect(aps["badge"] == nil)
        #expect(aps["alert"] != nil)
    }

    @Test("the payload names the account by its tag only, and has no account key without a tag (ADR-0031)")
    func accountTag() throws {
        #expect(try object("0123456789abcdef")[PushPayloadKey.account] as? String == "0123456789abcdef")
        #expect(try object(nil)[PushPayloadKey.account] == nil)
        #expect(try object(nil)["aps"] != nil)
    }
}
