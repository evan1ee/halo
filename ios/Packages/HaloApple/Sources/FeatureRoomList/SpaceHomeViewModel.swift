import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Drives the Space Home / Hierarchy screen for one Matrix Space.
@MainActor @Observable
public final class SpaceHomeViewModel {
    public let spaceID: RoomID
    private let port: any SpacePort
    private let pageSize: Int

    public private(set) var summary: SpaceSummary?
    public private(set) var items: [SpaceHierarchyItem] = []
    public private(set) var nextBatch: String?
    public private(set) var isLoading = false
    public private(set) var isLoadingMore = false
    public private(set) var isLeaving = false
    public private(set) var didLeave = false
    public private(set) var errorMessage: String?

    public init(spaceID: RoomID, port: any SpacePort, initialSummary: SpaceSummary? = nil, pageSize: Int = 50) {
        self.spaceID = spaceID
        self.port = port
        self.summary = initialSummary
        self.pageSize = max(1, pageSize)
    }

    public var title: String {
        summary?.name ?? String(localized: "Space", bundle: .module)
    }

    public var subSpaces: [SpaceHierarchyItem] {
        items.filter(\.isSpace)
    }

    public var childRooms: [SpaceHierarchyItem] {
        items.filter { !$0.isSpace }
    }

    public var canLoadMore: Bool {
        nextBatch != nil && !isLoadingMore && !isLoading
    }

    public func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        if summary == nil, let all = try? await port.spaces() {  // best-effort: hierarchy still loads without cached summary
            summary = all.first { $0.id == spaceID }
        }
        do throws(HaloError) {
            let page = try await port.hierarchy(spaceID: spaceID, from: nil, limit: pageSize, suggestedOnly: false)
            items = SpacePolicy.sortHierarchyItems(page.items)
            nextBatch = page.nextBatch
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .loadSpace)
        }
    }

    public func refresh() async {
        await load()
    }

    public func loadMore() async {
        guard let nextBatch, !isLoadingMore, !isLoading else { return }
        isLoadingMore = true
        errorMessage = nil
        defer { isLoadingMore = false }
        do throws(HaloError) {
            let page = try await port.hierarchy(spaceID: spaceID, from: nextBatch, limit: pageSize, suggestedOnly: false)
            var merged = items
            let existing = Set(items.map(\.id))
            for item in page.items where !existing.contains(item.id) {
                merged.append(item)
            }
            items = SpacePolicy.sortHierarchyItems(merged)
            self.nextBatch = page.nextBatch
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .loadSpace)
        }
    }

    public func leaveSpace() async -> Bool {
        guard !isLeaving else { return false }
        isLeaving = true
        errorMessage = nil
        defer { isLeaving = false }
        do throws(HaloError) {
            try await port.leaveSpace(spaceID)
            didLeave = true
            return true
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .leaveRoom)
            return false
        }
    }
}
