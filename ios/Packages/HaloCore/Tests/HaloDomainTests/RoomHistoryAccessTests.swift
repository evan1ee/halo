import HaloDomain
import Testing

@Suite("What new members see of earlier messages")
struct RoomHistoryAccessTests {
    @Test("each visibility, and a room without one")
    func values() {
        #expect(RoomHistoryAccess(content: ["history_visibility": "shared"]) == .everything)
        #expect(RoomHistoryAccess(content: ["history_visibility": "invited"]) == .sinceInvited)
        #expect(RoomHistoryAccess(content: ["history_visibility": "joined"]) == .sinceJoined)
        #expect(RoomHistoryAccess(content: nil) == .everything)
    }

    @Test("a visibility Halo doesn't offer is never taken for one it does")
    func others() {
        #expect(RoomHistoryAccess(content: ["history_visibility": "world_readable"]) == .anyoneEvenOutside)
        #expect(RoomHistoryAccess(content: ["history_visibility": "x"]) == .unknown("x"))
        #expect(!RoomHistoryAccess.anyoneEvenOutside.isOffered && !RoomHistoryAccess.unknown(nil).isOffered)
    }
}
