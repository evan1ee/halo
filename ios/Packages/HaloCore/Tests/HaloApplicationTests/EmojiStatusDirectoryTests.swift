import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Observation
import Synchronization
import Testing
@testable import HaloApplication

@MainActor
@Suite("EmojiStatusDirectory")
struct EmojiStatusDirectoryTests {
    private final class Clock: Sendable {
        private let time = Mutex(Date(timeIntervalSince1970: 0))
        var now: Date { time.withLock { $0 } }
        func advance(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
    }

    private func directory(_ profiles: FakeProfilePort, _ clock: Clock, sleep: (@Sendable (TimeInterval) async throws -> Void)? = nil) -> EmojiStatusDirectory {
        EmojiStatusDirectory(profiles: profiles, lifetime: 60, now: { clock.now }, sleep: sleep ?? { _ in throw CancellationError() })
    }

    @Test("a status is kept for its lifetime, then asked for again, and follows a change or a clear")
    func lifetime() async throws {
        let ann = try UserID("@ann:x.org"), clock = Clock(), profiles = FakeProfilePort()
        let directory = directory(profiles, clock)
        profiles.setStatus(EmojiStatus(emoji: "😴"), of: ann)
        #expect(directory.emoji(of: ann) == nil)
        await directory.refresh(ann)
        #expect(directory.emoji(of: ann) == "😴")
        profiles.setStatus(EmojiStatus(emoji: "☕"), of: ann)
        clock.advance(59)
        await directory.refresh(ann)
        #expect(directory.emoji(of: ann) == "😴")
        clock.advance(1)
        await directory.refresh(ann)
        #expect(directory.emoji(of: ann) == "☕")
        profiles.setStatus(nil, of: ann)
        clock.advance(60)
        await directory.refresh(ann)
        #expect(directory.emoji(of: ann) == nil)
    }

    @Test("asked again, a changed status shows at once, without waiting for its lifetime")
    func askAgain() async throws {
        let ann = try UserID("@ann:x.org"), clock = Clock(), profiles = FakeProfilePort()
        let directory = directory(profiles, clock)
        profiles.setStatus(EmojiStatus(emoji: "😴"), of: ann)
        await directory.refresh(ann)
        profiles.setStatus(EmojiStatus(emoji: "☕"), of: ann)
        await directory.refresh(ann)
        #expect(directory.emoji(of: ann) == "😴")
        directory.askAgain()
        #expect(directory.emoji(of: ann) == "😴" && directory.round == 1, "kept until the answer")
        await directory.refresh(ann)
        #expect(directory.emoji(of: ann) == "☕")
    }

    @Test("an older answer that arrives after a newer one is dropped")
    func lateAnswer() async throws {
        let ann = try UserID("@ann:x.org"), clock = Clock(), profiles = FakeProfilePort()
        let directory = directory(profiles, clock)
        profiles.setStatus(EmojiStatus(emoji: "😴"), of: ann)
        profiles.beforeNextStatusAnswer {
            profiles.setStatus(EmojiStatus(emoji: "☕"), of: ann)
            await directory.askAgain()
            await directory.refresh(ann)
        }
        await directory.refresh(ann)
        #expect(directory.emoji(of: ann) == "☕")
    }

    @Test("a failed request keeps the status already shown")
    func failure() async throws {
        let ann = try UserID("@ann:x.org"), clock = Clock(), profiles = FakeProfilePort()
        let directory = directory(profiles, clock)
        profiles.setStatus(EmojiStatus(emoji: "😴"), of: ann)
        await directory.refresh(ann)
        profiles.fail(with: .network(retryable: true))
        clock.advance(61)
        await directory.refresh(ann)
        #expect(directory.emoji(of: ann) == "😴")
    }

    @Test("a status stops showing at its end, and an open view is told")
    func expiry() async throws {
        let ann = try UserID("@ann:x.org"), clock = Clock(), profiles = FakeProfilePort()
        let (gate, open) = AsyncStream<Void>.makeStream()
        let directory = directory(profiles, clock, sleep: { _ in for await _ in gate { return } })
        profiles.setStatus(EmojiStatus(emoji: "😴", expiresAt: Date(timeIntervalSince1970: 120)), of: ann)
        await directory.refresh(ann)
        let (changes, changed) = AsyncStream<Void>.makeStream()
        withObservationTracking { #expect(directory.emoji(of: ann) == "😴") } onChange: { changed.yield() }
        clock.advance(120)
        #expect(directory.emoji(of: ann) == nil)
        open.yield()
        for await _ in changes { break }
    }

    @Test("one's own ended status is removed from the server; a running or endless one stays")
    func own() async throws {
        let clock = Clock(), profiles = FakeProfilePort()
        let directory = directory(profiles, clock)
        try await profiles.setOwnEmojiStatus(EmojiStatus(emoji: "😴"))
        clock.advance(3600)
        await directory.reconcileOwn()
        #expect(try await profiles.ownEmojiStatus() == EmojiStatus(emoji: "😴"))
        let later = EmojiStatus(emoji: "☕", expiresAt: Date(timeIntervalSince1970: 7200))
        try await profiles.setOwnEmojiStatus(later)
        await directory.reconcileOwn()
        #expect(try await profiles.ownEmojiStatus() == later)
        clock.advance(3600)
        await directory.reconcileOwn()
        #expect(try await profiles.ownEmojiStatus() == nil)
    }

    @Test("while Halo stays open, one's own status is removed when it ends")
    func ownTimer() async throws {
        let clock = Clock(), profiles = FakeProfilePort()
        let (done, finished) = AsyncStream<Void>.makeStream()
        let directory = directory(profiles, clock, sleep: { seconds in clock.advance(seconds); finished.yield() })
        try await profiles.setOwnEmojiStatus(EmojiStatus(emoji: "☕", expiresAt: Date(timeIntervalSince1970: 60)))
        await directory.reconcileOwn()
        for await _ in done { break }
        for _ in 0..<1000 where try await profiles.ownEmojiStatus() != nil { await Task.yield() }
        #expect(try await profiles.ownEmojiStatus() == nil)
    }
}
