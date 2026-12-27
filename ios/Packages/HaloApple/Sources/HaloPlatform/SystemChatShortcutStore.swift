import CoreSpotlight
import Foundation
import HaloDomain
import HaloFoundation
import Synchronization
import UniformTypeIdentifiers

/// `ChatShortcutPort` over a JSON file in the App Group (read by the app's intents) and the Spotlight index.
/// Spotlight items carry the chat name only; a result opens the chat through `HaloSpotlight.roomID(from:)`.
/// Everything that changes the index shares one store: its queue is what keeps a slow removal of a signed-out account's chats
/// from taking the next account's with it.
public struct SystemChatShortcutStore: ChatShortcutPort {
    public static let domain = "one.mbm.halo.chat"

    private let file: URL
    /// `nil` skips the Spotlight index (tests).
    private let index: (any ChatIndex)?
    private let queue = IndexQueue()

    public init(file: URL, indexName: String? = "one.mbm.halo.chats") {
        self.init(file: file, index: indexName.map { SpotlightChatIndex(name: $0) })
    }

    init(file: URL, index: (any ChatIndex)?) {
        self.file = file
        self.index = index
    }

    /// The default location: inside the App Group container, else Application Support.
    public static func defaultFile(bundle: Bundle = .main) -> URL {
        HaloShared.shareInboxDirectory(bundle: bundle).deletingLastPathComponent().appendingPathComponent("chat-shortcuts.json")
    }

    public func load() -> [ChatShortcut] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([ChatShortcut].self, from: data)) ?? []
    }

    public func replace(with shortcuts: [ChatShortcut]) async { await startReplacing(with: shortcuts).value }

    func startReplacing(with shortcuts: [ChatShortcut]) -> Task<Void, Never> {
        write(shortcuts)
        return queue.add { [index] in
            // Replace the whole domain so a left or renamed chat doesn't linger in Spotlight.
            await index?.removeAll()
            await index?.add(shortcuts)
        }
    }

    public func startClearing() -> Task<Void, Never> {
        write([])
        return queue.add { [index] in await index?.removeAll() }
    }

    private func write(_ shortcuts: [ChatShortcut]) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if shortcuts.isEmpty {
            try? FileManager.default.removeItem(at: file)
        } else if let data = try? JSONEncoder().encode(shortcuts) {
            try? data.write(to: file, options: .completeFileProtectionUntilFirstUserAuthentication)
        }
    }
}

/// The system index the chats are offered in.
protocol ChatIndex: Sendable {
    func removeAll() async
    func add(_ shortcuts: [ChatShortcut]) async
}

private struct SpotlightChatIndex: ChatIndex {
    let name: String
    private var index: CSSearchableIndex { CSSearchableIndex(name: name) }

    func removeAll() async {
        try? await index.deleteSearchableItems(withDomainIdentifiers: [SystemChatShortcutStore.domain])  // best-effort: system index or badge; a miss is repaired by the next update
    }

    func add(_ shortcuts: [ChatShortcut]) async {
        let items = shortcuts.map { shortcut -> CSSearchableItem in
            let attributes = CSSearchableItemAttributeSet(contentType: .content)
            attributes.title = shortcut.name
            attributes.displayName = shortcut.name
            return CSSearchableItem(uniqueIdentifier: shortcut.id, domainIdentifier: SystemChatShortcutStore.domain, attributeSet: attributes)
        }
        try? await index.indexSearchableItems(items)  // best-effort: system index or badge; a miss is repaired by the next update
    }
}

/// Runs changes one after another in the order they were added; adding never waits.
private final class IndexQueue: Sendable {
    private let last = Mutex<Task<Void, Never>?>(nil)

    func add(_ change: @escaping @Sendable () async -> Void) -> Task<Void, Never> {
        last.withLock { last in
            let previous = last
            let task = Task {
                await previous?.value
                await change()
            }
            last = task
            return task
        }
    }
}

/// Reads a Spotlight result's activity.
public enum HaloSpotlight {
    /// The room a `CSSearchableItemActionType` activity points at: the item's identifier, when it is a valid room ID.
    public static func roomID(fromIdentifier identifier: String?) -> RoomID? {
        identifier.flatMap { try? RoomID($0) }
    }
}
