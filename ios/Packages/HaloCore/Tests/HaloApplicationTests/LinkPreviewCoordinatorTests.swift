import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Synchronization
import Testing
@testable import HaloApplication

private final class Cell<Value: Sendable>: Sendable {
    private let box: Mutex<Value>
    init(_ value: Value) { box = Mutex(value) }
    var value: Value {
        get { box.withLock { $0 } }
        set { box.withLock { $0 = newValue } }
    }
}

@Suite("LinkPreviewCoordinator: no request before opt-in, encrypted gating, caching (M20-17, D148)")
struct LinkPreviewCoordinatorTests {
    private let url = URL(string: "https://example.org/post")!

    private func preview(_ url: URL, title: String = "Title") -> LinkPreview {
        LinkPreview(url: url, title: title, siteName: "Example", summary: nil, image: nil)
    }

    private func make(
        _ settings: LinkPreviewSettings, port: FakeLinkPreviewPort = FakeLinkPreviewPort(), capacity: Int = 200
    ) -> (LinkPreviewCoordinator, FakeLinkPreviewPort, Cell<LinkPreviewSettings>, Cell<Date>) {
        let box = Cell(settings)
        let clock = Cell(Date(timeIntervalSince1970: 0))
        let coordinator = LinkPreviewCoordinator(
            port: port, settings: { box.value }, now: { clock.value }, capacity: capacity, failureBackoff: 60)
        return (coordinator, port, box, clock)
    }

    @Test("with the defaults (both off) no request is made, in any room")
    func noRequestBeforeOptIn() async {
        let (coordinator, port, _, _) = make(LinkPreviewSettings())
        port.add(preview(url))
        #expect(await coordinator.preview(for: url, roomIsEncrypted: false) == nil)
        #expect(await coordinator.preview(for: url, roomIsEncrypted: true) == nil)
        #expect(await coordinator.preview(for: url, roomIsEncrypted: nil) == nil)
        #expect(port.requests.isEmpty)
        #expect(coordinator.cached(url) == nil)
    }

    @Test("only the encrypted-chats switch on: still no request")
    func secondSwitchAlone() async {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: false, inEncryptedChats: true))
        #expect(await coordinator.preview(for: url, roomIsEncrypted: true) == nil)
        #expect(await coordinator.preview(for: url, roomIsEncrypted: false) == nil)
        #expect(port.requests.isEmpty)
    }

    @Test("first switch on: an unencrypted chat asks; an encrypted or unknown one doesn't")
    func encryptedGating() async {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: true))
        port.add(preview(url))
        #expect(await coordinator.preview(for: url, roomIsEncrypted: true) == nil)
        #expect(await coordinator.preview(for: url, roomIsEncrypted: nil) == nil)
        #expect(port.requests.isEmpty)
        #expect(await coordinator.preview(for: url, roomIsEncrypted: false)?.title == "Title")
        #expect(port.requests == [url])
    }

    @Test("both switches on: an encrypted chat asks too")
    func encryptedOptIn() async {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: true, inEncryptedChats: true))
        port.add(preview(url))
        #expect(await coordinator.preview(for: url, roomIsEncrypted: true)?.title == "Title")
        #expect(port.requests == [url])
    }

    @Test("switching off stops requests at once; switching on starts them")
    func switchesAreReadEveryTime() async {
        let (coordinator, port, settings, _) = make(LinkPreviewSettings())
        let other = URL(string: "https://example.org/other")!
        port.add(preview(other))
        #expect(await coordinator.preview(for: other, roomIsEncrypted: false) == nil)
        settings.value.enabled = true
        #expect(await coordinator.preview(for: other, roomIsEncrypted: false) != nil)
        settings.value.enabled = false
        #expect(await coordinator.preview(for: URL(string: "https://example.org/third")!, roomIsEncrypted: false) == nil)
        #expect(port.requests == [other])
    }

    @Test("an answer is asked for once; scrolling back reads the cache, also without waiting")
    func cachesAnswers() async {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: true))
        port.add(preview(url))
        #expect(coordinator.cached(url) == nil)
        _ = await coordinator.preview(for: url, roomIsEncrypted: false)
        _ = await coordinator.preview(for: url, roomIsEncrypted: false)
        #expect(port.requests.count == 1)
        #expect(coordinator.cached(url) == .ready(preview(url)))
    }

    @Test("a page with nothing to show is remembered as nothing and not asked again")
    func cachesNothing() async {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: true))
        #expect(await coordinator.preview(for: url, roomIsEncrypted: false) == nil)
        #expect(await coordinator.preview(for: url, roomIsEncrypted: false) == nil)
        #expect(port.requests.count == 1)
        #expect(coordinator.cached(url) == .nothing)
    }

    @Test("a fragment is never sent and doesn't make a second entry")
    func fragmentDropped() async throws {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: true))
        let plain = try #require(URL(string: "https://example.org/post?x=1"))
        let withFragment = try #require(URL(string: "https://example.org/post?x=1#section"))
        port.add(preview(plain))
        _ = await coordinator.preview(for: withFragment, roomIsEncrypted: false)
        _ = await coordinator.preview(for: plain, roomIsEncrypted: false)
        #expect(port.requests == [plain])
    }

    @Test("a failure shows nothing, is remembered for a minute, then asked again")
    func failureBackoff() async {
        let (coordinator, port, _, clock) = make(LinkPreviewSettings(enabled: true))
        port.add(preview(url))
        port.fail(with: .network(retryable: true))
        #expect(await coordinator.preview(for: url, roomIsEncrypted: false) == nil)
        #expect(coordinator.cached(url) == nil)
        port.fail(with: nil)
        #expect(await coordinator.preview(for: url, roomIsEncrypted: false) == nil, "inside the backoff nothing is asked")
        #expect(port.requests.count == 1)
        clock.value = Date(timeIntervalSince1970: 61)
        #expect(await coordinator.preview(for: url, roomIsEncrypted: false)?.title == "Title")
        #expect(port.requests.count == 2)
    }

    @Test("two rows with the same link share one request")
    func sharesInFlight() async {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: true))
        port.add(preview(url))
        port.hold()
        async let first = coordinator.preview(for: url, roomIsEncrypted: false)
        async let second = coordinator.preview(for: url, roomIsEncrypted: false)
        while port.requests.isEmpty { await Task.yield() }
        port.release()
        let (a, b) = await (first, second)
        #expect(a != nil && a == b)
        #expect(port.requests.count == 1)
    }

    @Test("the cache is bounded: the least recently used address is dropped")
    func bounded() async throws {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: true), capacity: 2)
        let urls = try (1...3).map { try #require(URL(string: "https://example.org/\($0)")) }
        for item in urls { port.add(preview(item)) }
        for item in urls { _ = await coordinator.preview(for: item, roomIsEncrypted: false) }
        #expect(coordinator.cached(urls[0]) == nil)
        #expect(coordinator.cached(urls[1]) != nil)
        #expect(coordinator.cached(urls[2]) != nil)
    }

    @Test("reset forgets everything: one account's previews never answer for the next")
    func reset() async {
        let (coordinator, port, _, _) = make(LinkPreviewSettings(enabled: true))
        port.add(preview(url))
        _ = await coordinator.preview(for: url, roomIsEncrypted: false)
        coordinator.reset()
        #expect(coordinator.cached(url) == nil)
        _ = await coordinator.preview(for: url, roomIsEncrypted: false)
        #expect(port.requests.count == 2)
    }
}
