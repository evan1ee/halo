import Foundation
import HaloDomain
import HaloFoundation
import Synchronization
import Testing
@testable import HaloMatrixAdapter

@Suite("Blocking invitations (m.invite_permission_config)")
struct InviteBlockingAccountTests {
    private final class Server: Sendable {
        struct State {
            var versions = #"{"versions":["v1.17"],"unstable_features":{"org.matrix.msc4380.stable":true}}"#
            var content: String?
            var writes = 0
            var offline = false
            var ignoresWrites = false
        }
        let state: Mutex<State>
        init(_ content: String? = nil) { state = Mutex(State(content: content)) }

        var account: InviteBlockingAccount {
            InviteBlockingAccount(
                versions: {
                    if self.state.withLock({ $0.offline }) { throw URLError(.notConnectedToInternet) }
                    return Data(self.state.withLock { $0.versions }.utf8)
                },
                accountData: ServerAccountData(
                    read: { type in
                        #expect(type == "m.invite_permission_config")
                        return self.state.withLock { $0.content }.map { Data($0.utf8) }
                    },
                    write: { type, content in
                        #expect(type == "m.invite_permission_config")
                        self.state.withLock {
                            $0.writes += 1
                            if !$0.ignoresWrites { $0.content = content }
                        }
                    }))
        }
    }

    @Test("support is Matrix 1.18 or the finished proposal's flag", arguments: [
        (#"{"versions":["r0.6.1","v1.17"],"unstable_features":{"org.matrix.msc4380.stable":true}}"#, true),
        (#"{"versions":["v1.17","v1.18"]}"#, true),
        (#"{"versions":["v1.20"],"unstable_features":{"org.matrix.msc4380.stable":false}}"#, true),
        (#"{"versions":["v2.0"]}"#, true),
        (#"{"versions":["v1.17"]}"#, false),
        (#"{"versions":["v1.9"],"unstable_features":{"org.matrix.msc4380":true}}"#, false),
        (#"{"versions":["r0.18.0","r1.18","v1","v1.x"],"unstable_features":{"org.matrix.msc4380.stable":"yes"}}"#, false),
    ])
    func support(body: String, enforced: Bool) throws {
        #expect(try InviteBlockingAccount.isEnforced(versions: Data(body.utf8)) == enforced)
    }

    @Test("an answer that isn't a version list is an error, not a missing feature")
    func malformedVersions() {
        #expect(throws: HaloError.internal(code: "VERSIONS_DECODE")) { try InviteBlockingAccount.isEnforced(versions: Data("{}".utf8)) }
    }

    @Test("only `block` is on; nothing set is off; anything else is another app's rule")
    func mapping() async throws {
        #expect(try await Server().account.state() == .off)
        #expect(try await Server("{}").account.state() == .off)
        #expect(try await Server(#"{"default_action":null}"#).account.state() == .off)
        #expect(try await Server(#"{"default_action":"block"}"#).account.state() == .on)
        #expect(try await Server(#"{"default_action":"org.example.friends"}"#).account.state() == .otherRule)
        #expect(try await Server(#"{"default_action":1}"#).account.state() == .otherRule)
    }

    @Test("blocking and allowing keep other keys and return what the server then holds")
    func writing() async throws {
        let server = Server(#"{"org.example.note":1}"#)
        #expect(try await server.account.setBlocked(true) == .on)
        #expect(server.state.withLock { $0.content } == #"{"default_action":"block","org.example.note":1}"#)
        #expect(try await server.account.setBlocked(true) == .on)
        #expect(server.state.withLock { $0.writes } == 1, "nothing to change writes nothing")
        #expect(try await server.account.setBlocked(false) == .off)
        #expect(server.state.withLock { $0.content } == #"{"org.example.note":1}"#)
    }

    @Test("another app's rule is replaced by either choice")
    func replacesOtherRule() async throws {
        let server = Server(#"{"default_action":"org.example.friends"}"#)
        #expect(try await server.account.setBlocked(false) == .off)
        #expect(server.state.withLock { $0.content } == "{}")
    }

    @Test("a server that keeps the old value isn't reported as blocking")
    func notConfirmed() async throws {
        let server = Server()
        server.state.withLock { $0.ignoresWrites = true }
        #expect(try await server.account.setBlocked(true) == .off)
    }

    @Test("a server that doesn't enforce it gets nothing stored, whatever it holds")
    func unsupported() async throws {
        let server = Server(#"{"default_action":"block"}"#)
        server.state.withLock { $0.versions = #"{"versions":["v1.17"]}"# }
        #expect(try await server.account.state() == .unsupported)
        await #expect(throws: HaloError.unsupported("INVITE_BLOCKING")) { try await server.account.setBlocked(false) }
        #expect(server.state.withLock { $0.writes } == 0)
    }

    @Test("offline is an error, never off")
    func offline() async {
        let server = Server()
        server.state.withLock { $0.offline = true }
        await #expect(throws: HaloError.network(retryable: true)) { try await server.account.state() }
    }
}
