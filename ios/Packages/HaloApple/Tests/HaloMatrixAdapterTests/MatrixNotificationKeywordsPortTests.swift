import Foundation
import HaloFoundation
import Testing
@testable import HaloMatrixAdapter

@Suite("MatrixNotificationKeywordsPort")
struct MatrixNotificationKeywordsPortTests {
    @Test("Only the user's own, switched-on content rules are keywords")
    func parsesOnlyUserKeywords() throws {
        let body = """
        {"global":{"content":[
          {"rule_id":".m.rule.contains_user_name","default":true,"enabled":true,"pattern":"alice","actions":["notify"]},
          {"rule_id":"Launch","default":false,"enabled":true,"pattern":"Launch","actions":["notify"]},
          {"rule_id":"old","default":false,"enabled":false,"pattern":"old","actions":["notify"]},
          {"rule_id":"deploy day","default":false,"enabled":true,"actions":["notify"]}
        ],"override":[{"rule_id":"x","default":false,"enabled":true}]}}
        """
        #expect(MatrixNotificationKeywordsPort.parseKeywords(Data(body.utf8)) == ["Launch", "deploy day"])
        #expect(MatrixNotificationKeywordsPort.parseKeywords(Data("{}".utf8)).isEmpty)
        #expect(MatrixNotificationKeywordsPort.parseKeywords(Data("nope".utf8)).isEmpty)
    }

    @Test("The rule ID is percent-encoded so spaces, slashes and non-ASCII stay one path segment")
    func encodesRuleID() {
        #expect(MatrixNotificationKeywordsPort.rulePath("a b/c") == "_matrix/client/v3/pushrules/global/content/a%20b%2Fc")
        #expect(MatrixNotificationKeywordsPort.rulePath("Zoë").hasSuffix("Zo%C3%AB"))
    }
}
