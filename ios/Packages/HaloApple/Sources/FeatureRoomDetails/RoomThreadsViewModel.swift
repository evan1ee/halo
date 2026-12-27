import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// The threads of one chat, a page at a time.
@MainActor @Observable
public final class RoomThreadsViewModel {
    public private(set) var threads: [RoomThread] = []
    public private(set) var hasMore = false
    public private(set) var isLoading = false
    public private(set) var isLoadingMore = false
    public private(set) var error: String?
    /// Whether the server has answered: only then is an empty list known to be empty.
    public private(set) var hasLoaded = false

    private let port: any RoomPort
    private let room: RoomID
    private let media: MediaLoader?
    private var session: (any RoomThreadSession)?

    public init(port: any RoomPort, room: RoomID, media: MediaLoader? = nil) {
        self.port = port
        self.room = room
        self.media = media
    }

    /// Reads the list again from the newest thread, as far down as it is shown: coming back from a thread keeps the place, with
    /// the reply just sent counted.
    public func load() async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do throws(HaloError) {
            let fresh = try await port.openThreads(in: room)
            var loaded: [RoomThread] = [], more = true
            do throws(HaloError) {
                repeat {
                    let page = try await fresh.nextPage()
                    Self.merge(page.threads, into: &loaded)
                    more = page.hasMore
                } while more && loaded.count < max(threads.count, 1)
            } catch {
                await fresh.close()
                throw error
            }
            let old = session
            session = fresh
            threads = loaded
            hasMore = more
            hasLoaded = true
            await old?.close()
        } catch {
            guard !Task.isCancelled else { return }  // the page went away: opening a thread isn't a failure
            self.error = HaloErrorCopy.message(for: error)
        }
    }

    public func loadMore() async {
        guard !isLoading, !isLoadingMore, hasMore, let session else { return }
        isLoadingMore = true
        error = nil
        defer { isLoadingMore = false }
        do throws(HaloError) {
            let shown = threads.count
            // A page can add no thread (`RoomThreadPage`).
            while hasMore, threads.count == shown {
                let page = try await session.nextPage()
                // The list was read again meanwhile: this page belongs to the old one.
                guard session === self.session else { return }
                Self.merge(page.threads, into: &threads)
                hasMore = page.hasMore
            }
        } catch {
            guard !Task.isCancelled else { return }
            self.error = HaloErrorCopy.message(for: error)
        }
    }

    /// A thread that got a reply between two pages moves up, so the next page can repeat one already shown.
    private static func merge(_ page: [RoomThread], into threads: inout [RoomThread]) {
        let known = Set(threads.map(\.id))
        threads.append(contentsOf: page.filter { !known.contains($0.id) })
    }

    func avatarData(_ ref: MediaRef) async -> Data? {
        guard let media else { return nil }
        return try? await media.thumbnail(ref, width: 96, height: 96)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }
}
