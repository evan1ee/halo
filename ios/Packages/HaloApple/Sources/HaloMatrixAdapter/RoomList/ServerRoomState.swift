import Foundation
import HaloDomain
import HaloFoundation

/// Changing room state that holds more than the one value being changed. The SDK writes such an event back from its own copy, which
/// is behind until sync echoes the last change: two quick changes, or another administrator's, would silently undo each other.
/// The base is therefore read from the server, fields Halo doesn't know stay in it, and nothing is written when it can't be read.
struct ServerRoomState: Sendable {
    let api: ClientServerAPI
    let access: ClientServerAPI.Access
    let room: RoomID

    /// The server's content of a state event; `nil` when the room has none.
    func content(_ type: String, stateKey: String = "") async throws(HaloError) -> [String: Any]? {
        let encodedKey = stateKey.isEmpty ? "" : ClientServerAPI.escape(stateKey)
        let response = try await api.send(.get, access, path("state/\(ClientServerAPI.escape(type))/\(encodedKey)"))
        if response.status == 404, response.json?["errcode"] as? String == "M_NOT_FOUND" { return nil }
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "ROOM_STATE_READ") }
        guard let content = response.json else { throw .internal(code: "ROOM_STATE_MALFORMED") }
        return content
    }

    func write(_ type: String, stateKey: String = "", _ content: [String: Any]) async throws(HaloError) {
        let encodedKey = stateKey.isEmpty ? "" : ClientServerAPI.escape(stateKey)
        let response = try await api.send(.put, access, path("state/\(ClientServerAPI.escape(type))/\(encodedKey)"), body: content)
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "ROOM_STATE_WRITE") }
    }

    func path(_ rest: String) -> String { "rooms/\(ClientServerAPI.escape(room.rawValue))/\(rest)" }

    // MARK: Public directory listing

    func directoryVisibility() async throws(HaloError) -> RoomDirectoryVisibility {
        let response = try await api.send(.get, access, "directory/list/room/\(ClientServerAPI.escape(room.rawValue))")
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "ROOM_DIRECTORY_READ") }
        guard let raw = response.json?["visibility"] as? String,
              let visibility = RoomDirectoryVisibility(rawValue: raw)
        else { throw .internal(code: "ROOM_DIRECTORY_MALFORMED") }
        return visibility
    }

    func setDirectoryVisibility(_ visibility: RoomDirectoryVisibility) async throws(HaloError) {
        let response = try await api.send(
            .put, access, "directory/list/room/\(ClientServerAPI.escape(room.rawValue))",
            body: ["visibility": visibility.rawValue]
        )
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "ROOM_DIRECTORY_WRITE") }
    }

    // MARK: Power levels

    func setPowerLevel(_ level: Int64, for user: UserID, replacing old: Int64) async throws(HaloError) {
        // Without the event the server uses defaults that differ by room version; writing one would replace them all.
        guard let current = try await content("m.room.power_levels") else { throw .notFound }
        try await write("m.room.power_levels", try Self.powerLevels(current, setting: level, for: user, replacing: old))
    }

    static func powerLevels(_ content: [String: Any], setting level: Int64, for user: UserID, replacing old: Int64) throws(HaloError) -> [String: Any] {
        let usersDefault = integer(content["users_default"]) ?? 0
        var users = content["users"] as? [String: Any] ?? [:]
        guard (integer(users[user.rawValue]) ?? usersDefault) == old else { throw .invalidInput("CHANGED_MEANWHILE") }
        users[user.rawValue] = level == usersDefault ? nil : level
        var changed = content
        changed["users"] = users
        return changed
    }

    func powerLevelThresholds() async throws(HaloError) -> RoomPowerLevelThresholds {
        guard let current = try await content("m.room.power_levels") else { throw .notFound }
        return Self.thresholds(from: current)
    }

    func setPowerLevelThresholds(_ next: RoomPowerLevelThresholds, replacing old: RoomPowerLevelThresholds) async throws(HaloError) {
        guard let current = try await content("m.room.power_levels") else { throw .notFound }
        try await write("m.room.power_levels", try Self.powerLevels(current, updating: next, replacing: old))
    }

    static func thresholds(from content: [String: Any]) -> RoomPowerLevelThresholds {
        let events = content["events"] as? [String: Any] ?? [:]
        let stateDefault = integer(content["state_default"]) ?? 50
        return RoomPowerLevelThresholds(
            eventsDefault: integer(content["events_default"]) ?? 0,
            stateDefault: stateDefault,
            invite: integer(content["invite"]) ?? 0,
            kick: integer(content["kick"]) ?? 50,
            ban: integer(content["ban"]) ?? 50,
            redact: integer(content["redact"]) ?? 50,
            roomName: integer(events["m.room.name"]) ?? stateDefault,
            roomTopic: integer(events["m.room.topic"]) ?? stateDefault,
            roomAvatar: integer(events["m.room.avatar"]) ?? stateDefault,
            roomCanonicalAlias: integer(events["m.room.canonical_alias"]) ?? stateDefault,
            roomHistoryVisibility: integer(events["m.room.history_visibility"]) ?? stateDefault,
            roomPowerLevels: integer(events["m.room.power_levels"]) ?? stateDefault,
            usersDefault: integer(content["users_default"]) ?? 0
        )
    }

    static func powerLevels(
        _ content: [String: Any],
        updating next: RoomPowerLevelThresholds,
        replacing old: RoomPowerLevelThresholds
    ) throws(HaloError) -> [String: Any] {
        guard thresholds(from: content) == old else { throw .invalidInput("CHANGED_MEANWHILE") }
        var changed = content
        if next.eventsDefault != old.eventsDefault { changed["events_default"] = next.eventsDefault }
        if next.stateDefault != old.stateDefault { changed["state_default"] = next.stateDefault }
        if next.invite != old.invite { changed["invite"] = next.invite }
        if next.kick != old.kick { changed["kick"] = next.kick }
        if next.ban != old.ban { changed["ban"] = next.ban }
        if next.redact != old.redact { changed["redact"] = next.redact }

        var events = content["events"] as? [String: Any] ?? [:]
        var touchedEvents = false
        let eventUpdates: [(String, Int64, Int64)] = [
            ("m.room.name", next.roomName, old.roomName),
            ("m.room.topic", next.roomTopic, old.roomTopic),
            ("m.room.avatar", next.roomAvatar, old.roomAvatar),
            ("m.room.canonical_alias", next.roomCanonicalAlias, old.roomCanonicalAlias),
            ("m.room.history_visibility", next.roomHistoryVisibility, old.roomHistoryVisibility),
            ("m.room.power_levels", next.roomPowerLevels, old.roomPowerLevels),
        ]
        for (eventType, newValue, oldValue) in eventUpdates where newValue != oldValue {
            events[eventType] = newValue
            touchedEvents = true
        }
        if touchedEvents { changed["events"] = events }
        return changed
    }

    // MARK: Room upgrade & version capabilities

    func roomVersionCapabilities() async throws(HaloError) -> RoomVersionCapabilities? {
        let response = try await api.send(.get, access, "capabilities")
        if response.status == 404 { return nil }
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "CAPABILITIES_READ") }
        guard let json = response.json else { return nil }
        return Self.parseRoomVersionCapabilities(json)
    }

    static func parseRoomVersionCapabilities(_ json: [String: Any]) -> RoomVersionCapabilities? {
        guard let capabilities = json["capabilities"] as? [String: Any],
              let versions = capabilities["m.room_versions"] as? [String: Any],
              let defaultVersion = versions["default"] as? String else { return nil }
        let available = versions["available"] as? [String: String] ?? [:]
        var stable: [String] = []
        var unstable: [String] = []
        for (version, status) in available {
            if status == "stable" {
                stable.append(version)
            } else {
                unstable.append(version)
            }
        }
        if !stable.contains(defaultVersion) && available[defaultVersion] == nil {
            stable.append(defaultVersion)
        }
        return RoomVersionCapabilities(
            defaultVersion: defaultVersion,
            stableVersions: stable.sorted(),
            unstableVersions: unstable.sorted()
        )
    }

    func upgradeRoom(to newVersion: String) async throws(HaloError) -> RoomID {
        let response = try await api.send(.post, access, path("upgrade"), body: ["new_version": newVersion])
        switch (response.status, response.json?["errcode"] as? String) {
        case (200, _):
            guard let replacement = response.json?["replacement_room"] as? String else {
                throw .internal(code: "ROOM_UPGRADE_MALFORMED")
            }
            return try RoomID(replacement)
        case (400, "M_UNSUPPORTED_ROOM_VERSION"):
            throw .unsupported("ROOM_VERSION")
        case (400, _):
            throw .invalidInput("ROOM_VERSION")
        case (let status, _):
            throw ClientServerAPI.error(status: status, code: "ROOM_UPGRADE")
        }
    }

    // MARK: Server ACL

    func serverACL() async throws(HaloError) -> RoomServerACL {
        Self.parseServerACL(try await content("m.room.server_acl"))
    }

    static func parseServerACL(_ content: [String: Any]?) -> RoomServerACL {
        guard let content else { return .defaultUnconfigured }
        let allow = content["allow"] as? [String] ?? []
        let deny = content["deny"] as? [String] ?? []
        let allowIPLiterals = content["allow_ip_literals"] as? Bool ?? true
        return RoomServerACL(allow: allow, deny: deny, allowIPLiterals: allowIPLiterals, isConfigured: true)
    }

    func setServerACL(_ acl: RoomServerACL, ownServer: String?) async throws(HaloError) {
        let issues = RoomServerACLPolicy.validationIssues(for: acl, ownServer: ownServer)
        if issues.contains(.emptyAllowList) { throw .invalidInput("ACL_EMPTY_ALLOW") }
        if issues.contains(where: { if case .locksOutOwnServer = $0 { return true }; return false }) {
            throw .invalidInput("ACL_LOCKS_OUT_OWN_SERVER")
        }
        if issues.contains(where: { if case .invalidPattern = $0 { return true }; return false }) {
            throw .invalidInput("ACL_INVALID_PATTERN")
        }
        var updated = try await content("m.room.server_acl") ?? [:]
        updated["allow"] = acl.allow
        updated["deny"] = acl.deny
        updated["allow_ip_literals"] = acl.allowIPLiterals
        try await write("m.room.server_acl", updated)
    }

    // MARK: Per-room member profile

    enum FieldUpdate<T> {
        case unchanged
        case set(T)
    }

    func ownMemberProfile(userID: UserID) async throws(HaloError) -> RoomOwnProfile {
        Self.parseOwnMemberProfile(try await content("m.room.member", stateKey: userID.rawValue))
    }

    static func parseOwnMemberProfile(_ content: [String: Any]?) -> RoomOwnProfile {
        guard let content else { return RoomOwnProfile() }
        let rawName = content["displayname"] as? String
        let displayName = (rawName?.isEmpty == false) ? rawName : nil
        let avatar = MatrixRoomListPort.avatar(content["avatar_url"] as? String)
        return RoomOwnProfile(displayName: displayName, avatar: avatar)
    }

    func updateOwnMemberProfile(
        userID: UserID,
        displayName: FieldUpdate<String?>,
        avatarURL: FieldUpdate<String?>
    ) async throws(HaloError) {
        guard let current = try await content("m.room.member", stateKey: userID.rawValue) else { throw .notFound }
        let updated = try Self.updatedMemberContent(current, displayName: displayName, avatarURL: avatarURL)
        try await write("m.room.member", stateKey: userID.rawValue, updated)
    }

    static func updatedMemberContent(
        _ current: [String: Any],
        displayName: FieldUpdate<String?>,
        avatarURL: FieldUpdate<String?>
    ) throws(HaloError) -> [String: Any] {
        guard current["membership"] as? String == "join" else { throw .forbidden }
        var updated = current
        switch displayName {
        case .unchanged: break
        case .set(let value):
            if let value, !value.isEmpty {
                updated["displayname"] = value
            } else {
                updated.removeValue(forKey: "displayname")
            }
        }
        switch avatarURL {
        case .unchanged: break
        case .set(let value):
            if let value, !value.isEmpty {
                updated["avatar_url"] = value
            } else {
                updated.removeValue(forKey: "avatar_url")
            }
        }
        return updated
    }

    /// Rooms before version 10 may hold levels as strings.
    private static func integer(_ value: Any?) -> Int64? {
        (value as? NSNumber)?.int64Value ?? (value as? String).flatMap { Int64($0.trimmingCharacters(in: .whitespaces)) }
    }
}
