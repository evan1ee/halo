import Foundation
import HaloDomain
import HaloFoundation
import Testing

@Suite("SpacePolicy")
struct SpacePolicyTests {
    private func room(_ id: String) throws -> RoomID { try RoomID(id) }

    @Test("descendantRoomIDs is cycle-safe and excludes Space IDs")
    func descendantCycles() throws {
        let root = try room("!root:example.org")
        let subA = try room("!suba:example.org")
        let subB = try room("!subb:example.org")
        let chat1 = try room("!chat1:example.org")
        let chat2 = try room("!chat2:example.org")

        let spaces: [RoomID: SpaceSummary] = [
            root: SpaceSummary(id: root, name: "Root", childRoomIDs: [chat1, subA], subSpaceIDs: [subA]),
            subA: SpaceSummary(id: subA, name: "Sub A", childRoomIDs: [chat1, chat2], subSpaceIDs: [subB]),
            subB: SpaceSummary(id: subB, name: "Sub B", childRoomIDs: [chat2], subSpaceIDs: [root]),
        ]

        let descendants = SpacePolicy.descendantRoomIDs(for: root, spacesByID: spaces)
        #expect(descendants == [chat1, chat2])
        #expect(SpacePolicy.filteredRoomIDs(selectedSpace: nil, spacesByID: spaces) == nil)
        #expect(SpacePolicy.filteredRoomIDs(selectedSpace: root, spacesByID: spaces) == [chat1, chat2])
    }

    @Test("unreadIndicator deduplicates rooms across sub-spaces and respects low-priority")
    func unreadDeduplication() throws {
        let root = try room("!root:example.org")
        let sub = try room("!sub:example.org")
        let shared = try room("!shared:example.org")
        let quiet = try room("!quiet:example.org")
        let low = try room("!low:example.org")

        let spaces: [RoomID: SpaceSummary] = [
            root: SpaceSummary(id: root, name: "Root", childRoomIDs: [shared, quiet, low], subSpaceIDs: [sub]),
            sub: SpaceSummary(id: sub, name: "Sub", childRoomIDs: [shared]),
        ]

        let states: [RoomID: RoomReadState] = [
            shared: RoomReadState(roomID: shared, attention: true, hasUnread: true, display: .count(3), confidence: .exact, badgeCount: 3, reasons: []),
            quiet: RoomReadState(roomID: quiet, attention: false, hasUnread: true, display: .dot, confidence: .exact, badgeCount: 0, reasons: []),
            low: RoomReadState(roomID: low, attention: true, hasUnread: true, display: .count(5), confidence: .exact, badgeCount: 5, reasons: []),
        ]

        let indicator = SpacePolicy.unreadIndicator(
            for: root,
            spacesByID: spaces,
            roomStates: states,
            lowPriority: [low]
        )
        #expect(indicator.attentionCount == 3)
        #expect(indicator.hasQuietUnread == true)
        #expect(indicator.hasAnyUnread == true)
    }

    @Test("sortHierarchyItems orders by order key, suggested, isSpace, then name")
    func sorting() throws {
        let a = SpaceHierarchyItem(id: try room("!a:ex"), name: "Zeta", isSpace: false, isSuggested: false, order: "01")
        let b = SpaceHierarchyItem(id: try room("!b:ex"), name: "Beta", isSpace: false, isSuggested: true, order: nil)
        let c = SpaceHierarchyItem(id: try room("!c:ex"), name: "Sub", isSpace: true, isSuggested: false, order: nil)
        let d = SpaceHierarchyItem(id: try room("!d:ex"), name: "Alpha", isSpace: false, isSuggested: false, order: nil)
        let sorted = SpacePolicy.sortHierarchyItems([d, c, b, a])
        #expect(sorted.map(\.id) == [a.id, b.id, c.id, d.id])
    }

    @Test("HaloErrorCopy covers loadSpace and manageSpace without leaking raw codes")
    func errorCopy() {
        #expect(HaloErrorCopy.message(for: .forbidden, during: .loadSpace).contains("permission"))
        #expect(HaloErrorCopy.message(for: .network(retryable: true), during: .loadSpace).contains("connection"))
        #expect(HaloErrorCopy.message(for: .forbidden, during: .manageSpace).contains("permission"))
        #expect(HaloErrorCopy.message(for: .network(retryable: true), during: .manageSpace).contains("connection"))
        #expect(SpaceCapabilities.none == SpaceCapabilities())
    }
}
