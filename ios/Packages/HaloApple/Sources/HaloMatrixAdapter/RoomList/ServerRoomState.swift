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

    /// The server's content of a state event with an empty key; `nil` when the room has none.
    func content(_ type: String) async throws(HaloError) -> [String: Any]? {
        let response = try await api.send(.get, access, path("state/\(ClientServerAPI.escape(type))/"))
        if response.status == 404, response.json?["errcode"] as? String == "M_NOT_FOUND" { return nil }
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "ROOM_STATE_READ") }
        guard let content = response.json else { throw .internal(code: "ROOM_STATE_MALFORMED") }
        return content
    }

    func write(_ type: String, _ content: [String: Any]) async throws(HaloError) {
        let response = try await api.send(.put, access, path("state/\(ClientServerAPI.escape(type))/"), body: content)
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

    /// Rooms before version 10 may hold levels as strings.
    private static func integer(_ value: Any?) -> Int64? {
        (value as? NSNumber)?.int64Value ?? (value as? String).flatMap { Int64($0.trimmingCharacters(in: .whitespaces)) }
    }
}
