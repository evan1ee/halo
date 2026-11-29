import Foundation
#if canImport(ImageIO)
import ImageIO
#endif
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// The sticker panel of one room's composer (docs/features/STICKERS.md FR-3…FR-6).
@MainActor @Observable
public final class StickerPanelViewModel {
    public private(set) var snapshot = StickerLibrary.Snapshot()
    /// Search results for `query`; empty while the query is blank.
    public private(set) var results: [Sticker] = []
    public private(set) var sendError: String?
    public private(set) var isSending = false
    public var query = "" {
        didSet {
            guard query != oldValue else { return }
            searchGeneration += 1
            let generation = searchGeneration
            let text = query
            Task {
                let found = await library.search(text)
                if generation == searchGeneration { results = found }
            }
        }
    }

    private let library: StickerLibrary
    private let media: MediaLoader?
    private let room: RoomID?
    private let send: @MainActor (Sticker) async throws(HaloError) -> Void
    private var observation: Task<Void, Never>?
    private var searchGeneration = 0
    private let makeNewPack: (@MainActor (@escaping @MainActor () async -> Void) -> NewPackViewModel)?
    private let notice: EncryptionNotice?
    /// A sticker waiting for the user to confirm the one-time notice that sticker images aren't end-to-end encrypted.
    public private(set) var pendingNotice: Sticker?

    /// The one-time privacy notice (STICKERS §3): sticker packs and their images are not encrypted, also in encrypted rooms.
    public struct EncryptionNotice {
        let roomIsEncrypted: @MainActor () async -> Bool
        let isAcknowledged: @MainActor () -> Bool
        let acknowledge: @MainActor () -> Void

        public init(roomIsEncrypted: @escaping @MainActor () async -> Bool, isAcknowledged: @escaping @MainActor () -> Bool, acknowledge: @escaping @MainActor () -> Void) {
            self.roomIsEncrypted = roomIsEncrypted
            self.isAcknowledged = isAcknowledged
            self.acknowledge = acknowledge
        }
    }

    /// - Parameter send: sends the sticker into the room the panel belongs to.
    public init(library: StickerLibrary, media: MediaLoader? = nil, room: RoomID?,
        newPack: (@MainActor (@escaping @MainActor () async -> Void) -> NewPackViewModel)? = nil,
        notice: EncryptionNotice? = nil,
        send: @escaping @MainActor (Sticker) async throws(HaloError) -> Void
    ) {
        self.makeNewPack = newPack
        self.notice = notice
        self.library = library
        self.media = media
        self.room = room
        self.send = send
    }

    isolated deinit { observation?.cancel() }

    public var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Follows the library and loads it. Call when the panel appears.
    public func start() async {
        guard observation == nil else { return }
        let snapshots = await library.snapshots()
        observation = Task { [weak self] in
            for await snapshot in snapshots { self?.snapshot = snapshot }
        }
        await library.load(currentRoom: room)
    }

    /// Call when the panel closes: sends a pending recents write and frees any held animation slots.
    public func stop() async {
        observation?.cancel()
        observation = nil
        activeAnimations.removeAll()
        await library.flush()
    }

    /// Tap: sends the sticker at once (AC-S1) and counts it as recent. Returns `true` when sent; a failure keeps the panel open and says so.
    @discardableResult
    public func tap(_ sticker: Sticker) async -> Bool {
        guard !isSending else { return false }
        sendError = nil
        // First sticker into an encrypted room: tell the user once that the image itself isn't encrypted.
        if let notice, !notice.isAcknowledged(), await notice.roomIsEncrypted() {
            pendingNotice = sticker
            return false
        }
        return await deliver(sticker)
    }

    /// The user accepted the notice: the held sticker is sent. The acknowledgement (per device, not per room) is recorded
    /// only once the send succeeded, so a failed send doesn't use up the consent and the notice comes back on the next try.
    @discardableResult
    public func confirmNotice() async -> Bool {
        guard !isSending, let sticker = pendingNotice else { return false }
        pendingNotice = nil
        let sent = await deliver(sticker)
        if sent { notice?.acknowledge() }
        return sent
    }

    public func cancelNotice() { pendingNotice = nil }
    public func dismissSendError() { sendError = nil }

    /// Reloads sticker packs after a failure.
    public func retryLoad() async { await library.load(currentRoom: room) }

    /// `true` while the first load is in progress and no cached packs are shown yet.
    public var isLoading: Bool {
        !isSearching && snapshot.packs.isEmpty && (snapshot.phase == .unloaded || snapshot.phase == .loading)
    }

    @discardableResult
    private func deliver(_ sticker: Sticker) async -> Bool {
        isSending = true
        defer { isSending = false }
        do {
            try await send(sticker)
            await library.recordSent(sticker)
            return true
        } catch {
            sendError = error == .network(retryable: true)
                ? String(localized: "Can't reach the server. The sticker wasn't sent.", bundle: .module)
                : String(localized: "The sticker couldn't be sent (\(error.code)).", bundle: .module)
            return false
        }
    }

    public func isFavourite(_ sticker: Sticker) -> Bool { snapshot.favourites.contains { $0.ref == sticker.ref } }

    public func toggleFavourite(_ sticker: Sticker) async { await library.toggleFavourite(sticker.ref) }

    /// Removes a favourite whose pack or image is gone.
    public func removeUnavailable(_ ref: StickerRef) async { await library.toggleFavourite(ref) }

    public func thumbnail(for sticker: Sticker) async -> Data? {
        guard let media, let image = sticker.image else { return nil }
        return try? await media.thumbnail(image, width: 256, height: 256)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }

    /// The full image for the long-press preview (it may be animated); the thumbnail when it can't be loaded.
    public func previewContent(for sticker: Sticker) async -> Data? {
        guard let media, let image = sticker.image else { return nil }
        if let full = try? await media.content(image) { return full }  // best-effort: a picture that can't load shows its placeholder; nothing changes
        return try? await media.thumbnail(image, width: 256, height: 256)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }

    /// Largest file the grid plays by itself.
    static let autoplayLimit = 1_000_000
    /// Maximum number of stickers animating at once in the grid (STICKERS §5).
    public static let maxSimultaneousAnimations = 12

    /// Cells currently playing an animation; keyed per cell instance so the same sticker in two sections
    /// (for example Favourites and its pack) tracks its slots independently.
    @ObservationIgnored private var activeAnimations: Set<UUID> = []

    /// Number of visible cells currently holding an animation slot (for tests).
    var activeAnimationCount: Int { activeAnimations.count }

    /// The full file of a sticker that is animated, small enough to autoplay, and within `maxSimultaneousAnimations`; `nil` otherwise.
    /// Call `releaseAnimation(for:)` when the cell disappears or switches to another sticker.
    public func animatedContent(for sticker: Sticker, cell: UUID = UUID()) async -> Data? {
        guard activeAnimations.contains(cell) || activeAnimations.count < Self.maxSimultaneousAnimations else { return nil }
        guard let media, let image = sticker.image, (sticker.info?.size ?? 0) <= Self.autoplayLimit else { return nil }
        guard let full = try? await media.content(image), !Task.isCancelled,  // best-effort: a picture that can't load shows its placeholder; nothing changes
              full.count <= Self.autoplayLimit, Self.isAnimated(full) else { return nil }
        guard activeAnimations.contains(cell) || activeAnimations.count < Self.maxSimultaneousAnimations else { return nil }
        activeAnimations.insert(cell)
        return full
    }

    /// Frees a cell's animation slot when it scrolls off screen or changes sticker (STICKERS §5).
    public func releaseAnimation(for cell: UUID) {
        activeAnimations.remove(cell)
    }

    /// `true` for a GIF, APNG or WebP with more than one frame.
    nonisolated static func isAnimated(_ data: Data) -> Bool {
        #if canImport(ImageIO)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetCount(source) > 1
        #else
        return false
        #endif
    }

    /// `true` when the panel can create packs.
    public var canCreatePack: Bool { makeNewPack != nil }

    /// The creation screen's model; the panel reloads when a pack was created.
    public func beginNewPack() -> NewPackViewModel? {
        makeNewPack?({ [library, room] in await library.load(currentRoom: room) })
    }

    /// Why the panel has nothing to show, or `nil` when it has something.
    public var emptyMessage: String? {
        if isSearching { return results.isEmpty ? String(localized: "No stickers match “\(query)”.", bundle: .module) : nil }
        switch snapshot.phase {
        case .unloaded, .loading: return snapshot.packs.isEmpty ? String(localized: "Loading stickers…", bundle: .module) : nil
        case .failed: return String(localized: "Stickers couldn't be loaded.", bundle: .module)
        case .ready, .partial: return snapshot.packs.isEmpty ? String(localized: "No sticker packs yet.", bundle: .module) : nil
        }
    }

    /// Said when packs the user added can't be read any more (they left the room, or the pack was deleted).
    public var unavailableNotice: String? {
        let count = snapshot.unavailablePacks.count
        guard count > 0, !isSearching else { return nil }
        return String(localized: "\(count) packs you added are unavailable.", bundle: .module)
    }

    /// Removes the unavailable packs from the user's list (the notice's button).
    public func removeUnavailablePacks() async { await library.removeUnavailablePacks() }

    /// `true` when some pack sources couldn't be read, so the list may be incomplete.
    public var isIncomplete: Bool { snapshot.phase == .partial }
}
