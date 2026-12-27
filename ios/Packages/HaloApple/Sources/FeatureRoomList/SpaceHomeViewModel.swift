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
    private let availableRooms: [RoomListViewModel.Row]
    private let prepareAvatar: (@Sendable (Data) -> (mimeType: String, data: Data)?)?

    public private(set) var summary: SpaceSummary?
    public private(set) var items: [SpaceHierarchyItem] = []
    public private(set) var nextBatch: String?
    public private(set) var isLoading = false
    public private(set) var isLoadingMore = false
    public private(set) var isLeaving = false
    public private(set) var isMutating = false
    public private(set) var didLeave = false
    public private(set) var errorMessage: String?

    public init(
        spaceID: RoomID,
        port: any SpacePort,
        initialSummary: SpaceSummary? = nil,
        availableRooms: [RoomListViewModel.Row] = [],
        prepareAvatar: (@Sendable (Data) -> (mimeType: String, data: Data)?)? = nil,
        pageSize: Int = 50
    ) {
        self.spaceID = spaceID
        self.port = port
        self.summary = initialSummary
        self.availableRooms = availableRooms
        self.prepareAvatar = prepareAvatar
        self.pageSize = max(1, pageSize)
    }

    public var canEditName: Bool { summary?.capabilities.canEditName ?? false }
    public var canEditTopic: Bool { summary?.capabilities.canEditTopic ?? false }
    public var canEditInfo: Bool { canEditName || canEditTopic || canEditAvatar }
    public var canEditAvatar: Bool { (summary?.capabilities.canEditAvatar ?? false) && prepareAvatar != nil }
    public var canInvite: Bool { summary?.capabilities.canInvite ?? false }
    public var canManageChildren: Bool { summary?.capabilities.canManageChildren ?? false }

    public var addableRooms: [RoomListViewModel.Row] {
        let existing = Set(items.map(\.id))
        return availableRooms.filter { !$0.isInvite && !existing.contains($0.id) }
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

    public func saveDetails(name: String, topic: String) async -> Bool {
        guard canEditName || canEditTopic, !isMutating else { return false }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        if canEditName, trimmedName.isEmpty {
            errorMessage = HaloErrorCopy.message(for: .invalidInput("SPACE_NAME"), during: .manageSpace)
            return false
        }
        isMutating = true
        errorMessage = nil
        defer { isMutating = false }
        do throws(HaloError) {
            try await port.updateSpace(
                spaceID,
                name: canEditName ? trimmedName : nil,
                topic: canEditTopic ? trimmedTopic : nil
            )
            if let current = summary {
                summary = SpaceSummary(
                    id: current.id,
                    name: canEditName ? trimmedName : current.name,
                    topic: canEditTopic ? trimmedTopic : current.topic,
                    avatar: current.avatar,
                    canonicalAlias: current.canonicalAlias,
                    membership: current.membership,
                    memberCount: current.memberCount,
                    childRoomIDs: current.childRoomIDs,
                    subSpaceIDs: current.subSpaceIDs,
                    isTopLevel: current.isTopLevel,
                    canManageChildren: current.canManageChildren,
                    capabilities: current.capabilities,
                    inviter: current.inviter
                )
            }
            return true
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .manageSpace)
            return false
        }
    }

    public func uploadAvatar(_ rawData: Data) async -> Bool {
        guard canEditAvatar, let prepareAvatar, !isMutating else { return false }
        guard let prepared = prepareAvatar(rawData) else {
            errorMessage = HaloErrorCopy.message(for: .invalidInput("NOT_AN_IMAGE"), during: .changeRoomPhoto)
            return false
        }
        isMutating = true
        errorMessage = nil
        defer { isMutating = false }
        do throws(HaloError) {
            try await port.updateSpaceAvatar(spaceID, mimeType: prepared.mimeType, data: prepared.data)
            return true
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .changeRoomPhoto)
            return false
        }
    }

    public func inviteMember(_ rawUserID: String) async -> Bool {
        guard canInvite, !isMutating else { return false }
        let trimmed = rawUserID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let userID = try? UserID(trimmed) else {
            errorMessage = HaloErrorCopy.message(for: .invalidInput("INVITE_USER_ID"), during: .manageSpace)
            return false
        }
        isMutating = true
        errorMessage = nil
        defer { isMutating = false }
        do throws(HaloError) {
            try await port.inviteUser(userID, to: spaceID)
            return true
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .manageSpace)
            return false
        }
    }

    public func addRoom(_ roomID: RoomID, suggested: Bool) async -> Bool {
        guard canManageChildren, !isMutating else { return false }
        isMutating = true
        errorMessage = nil
        defer { isMutating = false }
        do throws(HaloError) {
            try await port.addChild(roomID, to: spaceID, suggested: suggested)
            await load()
            return true
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .manageSpace)
            return false
        }
    }

    public func toggleSuggested(_ item: SpaceHierarchyItem) async {
        guard canManageChildren, !isMutating else { return }
        isMutating = true
        errorMessage = nil
        defer { isMutating = false }
        do throws(HaloError) {
            try await port.setChildSuggested(
                item.id,
                in: spaceID,
                suggested: !item.isSuggested,
                via: item.via,
                order: item.order
            )
            await load()
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .manageSpace)
        }
    }

    public func removeChild(_ item: SpaceHierarchyItem) async {
        guard canManageChildren, !isMutating else { return }
        isMutating = true
        errorMessage = nil
        defer { isMutating = false }
        do throws(HaloError) {
            try await port.removeChild(item.id, from: spaceID)
            items.removeAll { $0.id == item.id }
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .manageSpace)
        }
    }
}
