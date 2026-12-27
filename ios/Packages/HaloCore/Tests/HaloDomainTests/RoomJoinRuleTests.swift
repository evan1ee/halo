import HaloDomain
import Testing

@Suite("Who can join a room")
struct RoomJoinRuleTests {
    @Test("the three rules Halo offers, and a room without a rule")
    func offered() {
        #expect(RoomJoinRule(content: ["join_rule": "invite"]) == .inviteOnly)
        #expect(RoomJoinRule(content: ["join_rule": "knock"]) == .askToJoin)
        #expect(RoomJoinRule(content: ["join_rule": "public"]) == .anyone)
        #expect(RoomJoinRule(content: nil) == .inviteOnly)
    }

    @Test("a rule Halo can't set is never taken for one it can")
    func others() {
        let allow: [[String: Any]] = [["type": "m.room_membership", "room_id": "!space:x.org"], ["type": "org.example.other"]]
        let restricted = RoomJoinRule(content: ["join_rule": "restricted", "allow": allow])
        #expect(restricted == .members(of: ["!space:x.org"], canAsk: false))
        #expect(RoomJoinRule(content: ["join_rule": "knock_restricted", "allow": allow]) == .members(of: ["!space:x.org"], canAsk: true))
        #expect(RoomJoinRule(content: ["join_rule": "private"]) == .unknown("private"))
        #expect(RoomJoinRule(content: [:]) == .unknown(nil))
        #expect(!restricted.isOffered && !RoomJoinRule.unknown("private").isOffered)
    }

    @Test("asking to join needs room version 7; a version that isn't a number doesn't count")
    func requests() {
        #expect(RoomJoinRule.supportsRequests(roomVersion: "7") && RoomJoinRule.supportsRequests(roomVersion: "12"))
        for version in ["6", "org.example.3", "", nil] { #expect(!RoomJoinRule.supportsRequests(roomVersion: version)) }
    }
}
