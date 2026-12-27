import Foundation
import HaloDomain
import Synchronization
import Testing
@testable import HaloPlatform

@Suite("SystemChatShortcutStore")
struct SystemChatShortcutStoreTests {
    private func makeFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("shortcuts-\(UUID().uuidString)/chat-shortcuts.json")
    }

    @Test("replace stores the chats for intents, and clear removes the file")
    func roundTrip() async {
        let file = makeFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = SystemChatShortcutStore(file: file, indexName: nil)
        #expect(store.load().isEmpty)
        let chats = [ChatShortcut(id: "!a:x.org", name: "Alpha"), ChatShortcut(id: "!b:x.org", name: "Beta")]
        await store.replace(with: chats)
        #expect(store.load() == chats)
        await store.clear()
        #expect(store.load().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test("a slow removal of the signed-out account's chats leaves the next account's in the file and in Spotlight")
    func slowRemoval() async {
        let file = makeFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let index = SlowIndex()
        let store = SystemChatShortcutStore(file: file, index: index)
        await store.replace(with: [ChatShortcut(id: "!old:x.org", name: "Old")])
        let next = [ChatShortcut(id: "!new:x.org", name: "New")]

        index.isSlow.withLock { $0 = true }
        let cleared = store.startClearing()
        #expect(store.load().isEmpty, "the file is gone before the index answers")
        let replaced = store.startReplacing(with: next)
        #expect(store.load() == next)
        for await _ in index.asked { break }  // the removal is under way, unanswered
        #expect(index.items.withLock { $0.map(\.name) } == ["Old"])
        index.answer.finish()
        await cleared.value
        await replaced.value

        #expect(index.items.withLock { $0 } == next)
        #expect(store.load() == next)
        #expect(index.mostAtOnce.withLock { $0 } == 1, "one change after another")
    }

    @Test("a damaged file reads as no chats")
    func damaged() throws {
        let file = makeFile()
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("nope".utf8).write(to: file)
        #expect(SystemChatShortcutStore(file: file, indexName: nil).load().isEmpty)
    }

    @Test("a Spotlight identifier opens only a valid room ID")
    func spotlightIdentifier() {
        #expect(HaloSpotlight.roomID(fromIdentifier: "!a:x.org")?.rawValue == "!a:x.org")
        #expect(HaloSpotlight.roomID(fromIdentifier: "not a room") == nil)
        #expect(HaloSpotlight.roomID(fromIdentifier: nil) == nil)
    }
}

/// An index whose removals, once `isSlow`, take effect only when `answer` finishes.
private final class SlowIndex: ChatIndex {
    let items = Mutex<[ChatShortcut]>([])
    let isSlow = Mutex(false)
    let mostAtOnce = Mutex(0)
    let asked: AsyncStream<Void>
    let answer: AsyncStream<Void>.Continuation
    private let ask: AsyncStream<Void>.Continuation
    private let answered: AsyncStream<Void>
    private let running = Mutex(0)

    init() {
        (asked, ask) = AsyncStream.makeStream()
        (answered, answer) = AsyncStream.makeStream()
    }

    func removeAll() async {
        begin()
        defer { end() }
        if isSlow.withLock({ $0 }) {
            ask.yield()
            for await _ in answered {}
        }
        items.withLock { $0 = [] }
    }

    func add(_ shortcuts: [ChatShortcut]) async {
        begin()
        defer { end() }
        items.withLock { $0 += shortcuts }
    }

    private func begin() {
        let now = running.withLock { $0 += 1; return $0 }
        mostAtOnce.withLock { $0 = max($0, now) }
    }

    private func end() { running.withLock { $0 -= 1 } }
}
