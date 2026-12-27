import HaloDomain
import HaloFoundation
import Testing
@testable import HaloTestSupport

@Suite("FakeInviteBlockingPort")
struct FakeInviteBlockingPortTests {
    @Test("listening yields at once, then for a change on another device")
    func changes() async throws {
        let port = FakeInviteBlockingPort()
        var changes = port.changes().makeAsyncIterator()
        await changes.next()
        #expect(try await port.state() == .off)
        port.changeElsewhere(to: .on)
        await changes.next()
        #expect(try await port.state() == .on)
        #expect(try await port.setBlocked(false) == .off)
    }

    @Test("a server without the setting refuses a change; a failing one throws")
    func refusals() async {
        let port = FakeInviteBlockingPort(.unsupported)
        await #expect(throws: HaloError.unsupported("INVITE_BLOCKING")) { try await port.setBlocked(true) }
        port.fail(with: .network(retryable: true))
        await #expect(throws: HaloError.network(retryable: true)) { try await port.state() }
    }
}
