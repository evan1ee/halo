import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureRoomDetails

@Suite("Room administration completeness models")
@MainActor
struct RoomAdminCompletenessModelTests {
    // MARK: - RoomUpgradeModel

    @Test("upgrade model loads capabilities, chooses recommended version, and returns replacement room")
    func upgradeModelFlow() async throws {
        let room = try RoomID("!room:hs.example")
        let replacement = try RoomID("!replacement:hs.example")
        let port = FakeRoomAdminPort(RoomAdminState(ownPowerLevel: .level(100), ownServer: "hs.example", roomVersion: "10", canUpgradeRoom: true))
        port.setVersionCapabilities(RoomVersionCapabilities(defaultVersion: "11", stableVersions: ["9", "10", "11", "12"]))
        port.setUpgradeResult(replacement)

        let model = RoomUpgradeModel(port: port, room: room, currentVersion: "10")
        await model.load()
        #expect(model.candidates == ["12", "11", "9"])
        #expect(model.selectedVersion == "11")
        #expect(model.canUpgrade)

        model.selectedVersion = "12"
        let result = await model.upgrade()
        #expect(result == replacement)
        #expect(model.upgradedRoomID == replacement)
        #expect(port.recordedUpgrades.count == 1)
        #expect(port.recordedUpgrades.first?.version == "12")
    }

    // MARK: - RoomPowerLevelsModel

    @Test("power levels model saves threshold changes and reports CAS conflicts")
    func powerLevelsModelCAS() async throws {
        let room = try RoomID("!room:hs.example")
        let port = FakeRoomAdminPort(RoomAdminState(ownPowerLevel: .level(100), canChangeRoles: true))
        port.setThresholds(RoomPowerLevelThresholds(eventsDefault: 0, kick: 50, ban: 50))

        let model = RoomPowerLevelsModel(port: port, room: room, ownPowerLevel: .level(100))
        await model.load()
        #expect(!model.hasChanges)

        model.draft.eventsDefault = 50
        #expect(model.canSave)

        // Simulate concurrent change on server.
        port.setThresholds(RoomPowerLevelThresholds(eventsDefault: 25, kick: 50, ban: 50))
        let conflicted = await model.save()
        #expect(!conflicted)
        #expect(model.error == "Someone else changed this meanwhile. Check it and try again.")

        // Reload and save cleanly.
        await model.load()
        model.draft.eventsDefault = 50
        let saved = await model.save()
        #expect(saved)
        #expect(model.error == nil)
        #expect(!model.hasChanges)
    }

    @Test("Room v12 infinite creator can edit high thresholds in model")
    func powerLevelsCreatorInfinite() async throws {
        let room = try RoomID("!room:hs.example")
        let port = FakeRoomAdminPort(RoomAdminState(ownPowerLevel: .infinite, canChangeRoles: true))
        port.setThresholds(RoomPowerLevelThresholds(ban: 250))

        let model = RoomPowerLevelsModel(port: port, room: room, ownPowerLevel: .infinite)
        await model.load()
        #expect(model.canEdit(\.ban))
        model.draft.ban = 50
        #expect(await model.save())
    }

    // MARK: - RoomOwnProfileModel

    @Test("own profile model loads, saves display name, removes avatar, and resets profile")
    func ownProfileModelFlow() async throws {
        let room = try RoomID("!room:hs.example")
        let details = RoomDetails(id: room, name: "Chat", topic: nil, isDirect: false, isEncrypted: false, joinedMemberCount: 2, notificationMode: .allMessages)
        let port = FakeRoomPort(details: details)
        port.setOwnProfile(RoomOwnProfile(displayName: "Alice Room", avatar: MediaRef(token: "mxc://hs.example/a")))

        var refreshCount = 0
        let model = RoomOwnProfileModel(port: port, room: room) { refreshCount += 1 }
        await model.load()
        #expect(model.displayName == "Alice Room")
        #expect(model.hasAvatar)

        model.displayName = "Alice Work"
        #expect(model.hasNameChange)
        #expect(await model.saveDisplayName())
        #expect(port.ownProfileNameChanges == ["Alice Work"])
        #expect(refreshCount == 1)

        #expect(await model.removeAvatar())
        #expect(port.ownProfileAvatarRemovals == 1)
        #expect(!model.hasAvatar)

        #expect(await model.resetToAccountProfile())
        #expect(port.ownProfileResets == 1)
        #expect(model.displayName.isEmpty)
        #expect(refreshCount == 3)
    }

    // MARK: - RoomServerACLModel

    @Test("server ACL model blocks saving empty allow list or own-server lockout, then saves valid rules")
    func serverACLModelGuardrails() async throws {
        let room = try RoomID("!room:hs.example")
        let port = FakeRoomAdminPort(RoomAdminState(ownPowerLevel: .level(100), ownServer: "hs.example", canChangeServerACL: true))
        port.setServerACLValue(.defaultUnconfigured)

        let model = RoomServerACLModel(port: port, room: room, ownServer: "hs.example")
        await model.load()
        #expect(!model.isConfigured)
        #expect(model.allow == ["*"])

        model.removeAllow("*")
        #expect(model.validationIssues.contains(.emptyAllowList))
        #expect(!model.canSave)
        #expect(!(await model.save()))

        #expect(model.addAllow("*"))
        #expect(model.addDeny("HS.EXAMPLE"))
        #expect(model.validationIssues == [.locksOutOwnServer("hs.example")])
        #expect(!model.canSave)

        model.removeDeny("hs.example")
        #expect(model.addDeny("spam.example"))
        model.allowIPLiterals = false
        #expect(model.validationIssues.isEmpty)
        #expect(model.canSave)
        #expect(await model.save())
        #expect(model.isConfigured)
        #expect(port.recordedServerACLs.count == 1)
    }
}
