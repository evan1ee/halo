import HaloDomain
import HaloFoundation
import Testing

@Suite("Room administration completeness domain policies")
struct RoomAdminCompletenessTests {
    // MARK: - RoomUpgradePolicy

    @Test("candidate versions exclude current, sort numerically descending, and pick server default")
    func upgradeCandidates() {
        let caps = RoomVersionCapabilities(
            defaultVersion: "11",
            stableVersions: ["9", "10", "11", "12", "org.example.custom", "11"],
            unstableVersions: ["13-draft"]
        )
        let candidates = RoomUpgradePolicy.candidateVersions(current: "10", capabilities: caps)
        #expect(candidates == ["12", "11", "9", "org.example.custom"])
        #expect(RoomUpgradePolicy.recommendedTarget(current: "10", capabilities: caps) == "11")
        #expect(RoomUpgradePolicy.recommendedTarget(current: "11", capabilities: caps) == "12")
    }

    @Test("fallback versions exclude current when server capabilities are unavailable")
    func upgradeFallback() {
        let candidates = RoomUpgradePolicy.candidateVersions(current: "11", capabilities: nil)
        #expect(candidates == ["12", "10"])
        #expect(RoomUpgradePolicy.recommendedTarget(current: "11", capabilities: nil) == "12")
    }

    @Test("custom room version validation trims and rejects blanks, spaces, and overly long strings")
    func customVersionValidation() {
        #expect(RoomUpgradePolicy.validatedCustomVersion("  12 ") == "12")
        #expect(RoomUpgradePolicy.validatedCustomVersion("") == nil)
        #expect(RoomUpgradePolicy.validatedCustomVersion("12 beta") == nil)
        #expect(RoomUpgradePolicy.validatedCustomVersion(String(repeating: "a", count: 33)) == nil)
    }

    // MARK: - RoomPowerLevelsPolicy

    @Test("finite admin cannot modify or raise thresholds above own power level")
    func finitePowerLevelValidation() {
        let old = RoomPowerLevelThresholds(eventsDefault: 0, stateDefault: 50, kick: 50, ban: 100, roomPowerLevels: 100, usersDefault: 0)
        var raiseAboveOwn = old
        raiseAboveOwn.eventsDefault = 75
        #expect(throws: HaloError.forbidden) {
            try RoomPowerLevelsPolicy.validate(updating: raiseAboveOwn, from: old, ownPowerLevel: .level(50))
        }

        var lowerAdminOnly = old
        lowerAdminOnly.ban = 50
        #expect(throws: HaloError.forbidden) {
            try RoomPowerLevelsPolicy.validate(updating: lowerAdminOnly, from: old, ownPowerLevel: .level(50))
        }

        var allowed = old
        allowed.eventsDefault = 50
        #expect(throws: Never.self) {
            try RoomPowerLevelsPolicy.validate(updating: allowed, from: old, ownPowerLevel: .level(50))
        }
    }

    @Test("Room v12 infinite creator power level can edit any finite threshold")
    func creatorInfinitePowerLevel() {
        let old = RoomPowerLevelThresholds(ban: 200, roomPowerLevels: 1000)
        var next = old
        next.ban = 50
        next.roomPowerLevels = 100
        #expect(throws: Never.self) {
            try RoomPowerLevelsPolicy.validate(updating: next, from: old, ownPowerLevel: .infinite)
        }
    }

    @Test("selectable levels keep non-standard current values visible")
    func selectableLevels() {
        #expect(RoomPowerLevelsPolicy.selectableLevels(current: 25, usersDefault: 0, ownPowerLevel: .level(50)) == [0, 25, 50])
        #expect(RoomPowerLevelsPolicy.selectableLevels(current: 100, usersDefault: 10, ownPowerLevel: .level(100)) == [10, 50, 100])
        #expect(RoomPowerLevelsPolicy.selectableLevels(current: 75, usersDefault: 0, ownPowerLevel: .infinite) == [0, 50, 75, 100])
    }

    // MARK: - RoomServerACLPolicy

    @Test("glob matching supports * and ? case-insensitively")
    func aclGlobMatching() {
        #expect(RoomServerACLPolicy.matches(server: "matrix.Example.org", pattern: "*.example.org"))
        #expect(RoomServerACLPolicy.matches(server: "a1.example.org", pattern: "a?.example.org"))
        #expect(!RoomServerACLPolicy.matches(server: "ab1.example.org", pattern: "a?.example.org"))
        #expect(RoomServerACLPolicy.matches(server: "anything.test", pattern: "*"))
    }

    @Test("IP literal detection recognizes IPv4 and IPv6 with optional ports")
    func aclIPLiteralDetection() {
        #expect(RoomServerACLPolicy.isIPLiteral("192.168.1.1"))
        #expect(RoomServerACLPolicy.isIPLiteral("10.0.0.1:8448"))
        #expect(RoomServerACLPolicy.isIPLiteral("[::1]:8448"))
        #expect(RoomServerACLPolicy.isIPLiteral("2001:db8::1"))
        #expect(!RoomServerACLPolicy.isIPLiteral("matrix.org"))
        #expect(!RoomServerACLPolicy.isIPLiteral("matrix.org:8448"))
        #expect(!RoomServerACLPolicy.isIPLiteral("999.1.1.1"))
    }

    @Test("server ACL evaluation order checks IP literals, then deny, then allow")
    func aclEvaluation() {
        let acl = RoomServerACL(allow: ["*"], deny: ["evil.example", "*.bad.example"], allowIPLiterals: false)
        #expect(RoomServerACLPolicy.isServerAllowed("good.example", by: acl))
        #expect(!RoomServerACLPolicy.isServerAllowed("evil.example", by: acl))
        #expect(!RoomServerACLPolicy.isServerAllowed("sub.bad.example", by: acl))
        #expect(!RoomServerACLPolicy.isServerAllowed("127.0.0.1:8448", by: acl))
    }

    @Test("validation blocks empty allow list, denying own server, omitting own server, and invalid patterns")
    func aclValidationGuardrails() {
        let empty = RoomServerACL(allow: [], deny: [], allowIPLiterals: true)
        #expect(RoomServerACLPolicy.validationIssues(for: empty, ownServer: "hs.example").contains(.emptyAllowList))

        let deniedOwn = RoomServerACL(allow: ["*"], deny: ["hs.example"], allowIPLiterals: true)
        #expect(RoomServerACLPolicy.validationIssues(for: deniedOwn, ownServer: "hs.example") == [.locksOutOwnServer("hs.example")])

        let omittedOwn = RoomServerACL(allow: ["other.example"], deny: [], allowIPLiterals: true)
        #expect(RoomServerACLPolicy.validationIssues(for: omittedOwn, ownServer: "hs.example") == [.locksOutOwnServer("hs.example")])

        let badPattern = RoomServerACL(allow: ["bad pattern"], deny: [], allowIPLiterals: true)
        #expect(RoomServerACLPolicy.validationIssues(for: badPattern, ownServer: nil).contains(.invalidPattern("bad pattern")))

        let valid = RoomServerACL(allow: ["*"], deny: ["spam.example"], allowIPLiterals: true)
        #expect(RoomServerACLPolicy.validationIssues(for: valid, ownServer: "hs.example").isEmpty)
    }

    // MARK: - Error Copy

    @Test("new room administration activities produce distinct localized messages")
    func errorCopy() {
        #expect(HaloErrorCopy.message(for: .unsupported("ROOM_VERSION"), during: .upgradeRoom) == "Your server doesn't support that room version.")
        #expect(HaloErrorCopy.message(for: .invalidInput("CHANGED_MEANWHILE"), during: .changePowerLevels) == "Someone else changed this meanwhile. Check it and try again.")
        #expect(HaloErrorCopy.message(for: .invalidInput("ACL_EMPTY_ALLOW"), during: .changeServerACL).contains("allowed server"))
        #expect(HaloErrorCopy.message(for: .invalidInput("ACL_LOCKS_OUT_OWN_SERVER"), during: .changeServerACL).contains("own server"))
        #expect(HaloErrorCopy.message(for: .forbidden, during: .changeOwnRoomProfile).contains("profile"))
    }
}
