import FeatureTimeline
import Foundation
import HaloDomain
import HaloFoundation
import Synchronization
import Testing

@MainActor
@Suite("Timeline badge notices")
struct TimelineBadgeModelTests {
    // swiftlint:disable force_try
    private let real = try! EventID("$real:x.org")
    private let forged = try! EventID("$forged:x.org")
    // swiftlint:enable force_try

    @Test func aNoticeIsCheckingUntilTheRoomSaysWhetherItsAwardIsReal() async {
        let model = TimelineBadgeModel()
        #expect(model.status(of: real) == .checking)
        await model.check(real)
        #expect(model.status(of: real) == .checking)  // no badge service: never claims either way

        let real = real
        model.verify = { award in award == real }
        await model.check(real)
        await model.check(forged)
        #expect(model.status(of: real) == .verified)
        #expect(model.status(of: forged) == .unverified)
    }

    @Test func anUnreadableRoomLeavesItCheckingAndAChangeChecksAgain() async throws {
        let model = TimelineBadgeModel()
        let readable = Mutex(false)
        let real = real
        model.verify = { award in readable.withLock { $0 } ? award == real : nil }
        await model.check(real)
        #expect(model.status(of: real) == .checking)

        let (stream, continuation) = AsyncStream<Void>.makeStream()
        model.changes = { stream }
        model.follow()
        readable.withLock { $0 = true }
        continuation.yield()
        for _ in 0..<50 where model.status(of: real) != .verified { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.status(of: real) == .verified)
        continuation.finish()
    }
}
