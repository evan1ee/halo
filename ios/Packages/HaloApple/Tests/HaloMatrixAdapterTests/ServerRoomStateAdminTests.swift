import Foundation
import HaloDomain
import HaloFoundation
import Testing
@testable import HaloMatrixAdapter

@Suite("Server room state: upgrade, thresholds, ACL, and own member profile")
struct ServerRoomStateAdminTests {
    // MARK: - Room upgrade & capabilities

    @Test("parses room version capabilities and separates stable from unstable versions")
    func capabilitiesParsing() async throws {
        let server = ScriptedServer([
            (200, #"{"capabilities":{"m.room_versions":{"default":"11","available":{"9":"stable","10":"stable","11":"stable","12":"stable","org.matrix.msc9999":"unstable"}}}}"#),
        ])
        let caps = try #require(try await server.roomState.roomVersionCapabilities())
        #expect(server.calls == ["GET capabilities"])
        #expect(caps.defaultVersion == "11")
        #expect(Set(caps.stableVersions) == Set(["9", "10", "11", "12"]))
        #expect(caps.unstableVersions == ["org.matrix.msc9999"])
    }

    @Test("upgrades room via POST /rooms/{roomId}/upgrade and maps errors")
    func roomUpgrade() async throws {
        let ok = ScriptedServer([(200, #"{"replacement_room":"!new:hs.example"}"#)])
        let replacement = try await ok.roomState.upgradeRoom(to: "12")
        #expect(replacement == (try RoomID("!new:hs.example")))
        #expect(ok.calls == ["POST rooms/%21r%3Ahs.example/upgrade"])
        #expect(ok.bodies.first?["new_version"] as? String == "12")

        let unsupported = ScriptedServer([(400, #"{"errcode":"M_UNSUPPORTED_ROOM_VERSION"}"#)])
        await #expect(throws: HaloError.unsupported("ROOM_VERSION")) {
            try await unsupported.roomState.upgradeRoom(to: "99")
        }

        let forbidden = ScriptedServer([(403, #"{"errcode":"M_FORBIDDEN"}"#)])
        await #expect(throws: HaloError.forbidden) {
            try await forbidden.roomState.upgradeRoom(to: "12")
        }
    }

    // MARK: - Granular power level thresholds

    @Test("reads stringified pre-v10 thresholds and applies Matrix defaults")
    func thresholdsParsing() async throws {
        let server = ScriptedServer([
            (200, #"{"events_default":"5","state_default":60,"events":{"m.room.name":"25","m.room.power_levels":100}}"#),
        ])
        let thresholds = try await server.roomState.powerLevelThresholds()
        #expect(thresholds.eventsDefault == 5)
        #expect(thresholds.stateDefault == 60)
        #expect(thresholds.invite == 0)
        #expect(thresholds.kick == 50)
        #expect(thresholds.ban == 50)
        #expect(thresholds.redact == 50)
        #expect(thresholds.roomName == 25)
        #expect(thresholds.roomTopic == 60)
        #expect(thresholds.roomPowerLevels == 100)
    }

    @Test("updates only changed thresholds while preserving unknown fields, users, notifications, and untouched events")
    func thresholdsCASWrite() async throws {
        let initial = #"{"users":{"@ann:hs.example":100},"notifications":{"room":20},"events":{"m.room.tombstone":100,"m.room.name":50},"org.example.extra":true}"#
        let server = ScriptedServer([
            (200, initial),
            (200, #"{"event_id":"$1"}"#),
        ])
        let old = RoomPowerLevelThresholds(roomPowerLevels: 50)
        var next = old
        next.eventsDefault = 50
        next.roomName = 100
        try await server.roomState.setPowerLevelThresholds(next, replacing: old)
        #expect(server.calls == ["GET rooms/%21r%3Ahs.example/state/m.room.power_levels/", "PUT rooms/%21r%3Ahs.example/state/m.room.power_levels/"])
        let body = try #require(server.bodies.first)
        #expect(body["events_default"] as? Int == 50)
        #expect(body["users"] as? [String: Int] == ["@ann:hs.example": 100])
        #expect(body["notifications"] as? [String: Int] == ["room": 20])
        #expect(body["org.example.extra"] as? Bool == true)
        let events = try #require(body["events"] as? [String: Int])
        #expect(events["m.room.name"] == 100)
        #expect(events["m.room.tombstone"] == 100)
    }

    @Test("rejects threshold update without PUT when live state changed meanwhile")
    func thresholdsCASConflict() async throws {
        let server = ScriptedServer([
            (200, #"{"events_default":50}"#),
        ])
        var next = RoomPowerLevelThresholds()
        next.eventsDefault = 100
        await #expect(throws: HaloError.invalidInput("CHANGED_MEANWHILE")) {
            try await server.roomState.setPowerLevelThresholds(next, replacing: RoomPowerLevelThresholds())
        }
        #expect(server.calls.count == 1)
    }

    // MARK: - Server ACL

    @Test("missing m.room.server_acl returns unconfigured default")
    func serverACLMissing() async throws {
        let server = ScriptedServer([(404, #"{"errcode":"M_NOT_FOUND"}"#)])
        let acl = try await server.roomState.serverACL()
        #expect(acl == .defaultUnconfigured)
        #expect(!acl.isConfigured)
    }

    @Test("server ACL write preserves unknown fields and blocks empty allow or own-server lockout before PUT")
    func serverACLWriteAndGuardrails() async throws {
        let validServer = ScriptedServer([
            (200, #"{"allow":["*"],"deny":[],"allow_ip_literals":true,"org.example.note":"keep"}"#),
            (200, #"{"event_id":"$2"}"#),
        ])
        let acl = RoomServerACL(allow: ["*"], deny: ["evil.example"], allowIPLiterals: false)
        try await validServer.roomState.setServerACL(acl, ownServer: "hs.example")
        #expect(validServer.calls == ["GET rooms/%21r%3Ahs.example/state/m.room.server_acl/", "PUT rooms/%21r%3Ahs.example/state/m.room.server_acl/"])
        let body = try #require(validServer.bodies.first)
        #expect(body["deny"] as? [String] == ["evil.example"])
        #expect(body["allow_ip_literals"] as? Bool == false)
        #expect(body["org.example.note"] as? String == "keep")

        let noNetwork = ScriptedServer([])
        await #expect(throws: HaloError.invalidInput("ACL_EMPTY_ALLOW")) {
            try await noNetwork.roomState.setServerACL(RoomServerACL(allow: [], deny: [], allowIPLiterals: true), ownServer: "hs.example")
        }
        await #expect(throws: HaloError.invalidInput("ACL_LOCKS_OUT_OWN_SERVER")) {
            try await noNetwork.roomState.setServerACL(RoomServerACL(allow: ["*"], deny: ["hs.example"], allowIPLiterals: true), ownServer: "hs.example")
        }
        #expect(noNetwork.calls.isEmpty)
    }

    // MARK: - Per-room member profile

    @Test("updates own m.room.member preserving membership=join and unknown fields")
    func ownMemberProfileUpdate() async throws {
        let server = ScriptedServer([
            (200, #"{"membership":"join","displayname":"Old","join_authorised_via_users_server":"@mod:hs.example"}"#),
            (200, #"{"event_id":"$3"}"#),
        ])
        let me = try UserID("@ann:hs.example")
        try await server.roomState.updateOwnMemberProfile(userID: me, displayName: .set("Room Ann"), avatarURL: .set("mxc://hs.example/avatar"))
        #expect(server.calls == [
            "GET rooms/%21r%3Ahs.example/state/m.room.member/%40ann%3Ahs.example",
            "PUT rooms/%21r%3Ahs.example/state/m.room.member/%40ann%3Ahs.example",
        ])
        let body = try #require(server.bodies.first)
        #expect(body["membership"] as? String == "join")
        #expect(body["displayname"] as? String == "Room Ann")
        #expect(body["avatar_url"] as? String == "mxc://hs.example/avatar")
        #expect(body["join_authorised_via_users_server"] as? String == "@mod:hs.example")
    }

    @Test("refuses updating m.room.member when user is not joined")
    func ownMemberProfileRequiresJoin() async throws {
        let server = ScriptedServer([(200, #"{"membership":"invite","displayname":"Ann"}"#)])
        let me = try UserID("@ann:hs.example")
        await #expect(throws: HaloError.forbidden) {
            try await server.roomState.updateOwnMemberProfile(userID: me, displayName: .set("New"), avatarURL: .unchanged)
        }
        #expect(server.calls.count == 1)
    }
}
