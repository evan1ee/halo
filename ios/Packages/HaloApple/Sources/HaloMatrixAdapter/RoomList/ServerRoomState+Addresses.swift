import Foundation
import HaloDomain
import HaloFoundation

/// A room's addresses: names in the server's directory that lead to the room, and the ones the room itself announces
/// (`m.room.canonical_alias`). An address has to be in the directory before the room may announce it.
///
/// The SDK's calls hide too much for clear errors: its removal takes an address it couldn't look up (no network) for one that is gone,
/// and a taken address is told apart only before the attempt.
extension ServerRoomState {
    private static let event = "m.room.canonical_alias"

    func addresses() async throws(HaloError) -> RoomAddresses {
        let content = try await content(Self.event)
        return RoomAddresses(
            main: (content?["alias"] as? String).flatMap { try? RoomAlias($0) },
            others: (content?["alt_aliases"] as? [String] ?? []).compactMap { try? RoomAlias($0) }, onOwnServer: try await directoryAddresses())
    }

    private func directoryAddresses() async throws(HaloError) -> [RoomAlias] {
        let response = try await api.send(.get, access, path("aliases"))
        // A server without this call still has the announced addresses.
        if response.json?["errcode"] as? String == "M_UNRECOGNIZED" { return [] }
        guard response.status == 200 else { throw ClientServerAPI.error(status: response.status, code: "ROOM_ALIASES_READ") }
        return (response.json?["aliases"] as? [String] ?? []).compactMap { try? RoomAlias($0) }
    }

    /// Makes the address and announces it; the first one becomes the main one. Either both happen or, as far as the server lets it, neither.
    func addAddress(_ alias: RoomAlias) async throws(HaloError) {
        let created = try await createInDirectory(alias)
        do throws(HaloError) {
            try await announce { Self.adding(alias, to: $0) }
        } catch {
            if created { _ = try? await api.send(.delete, access, Self.directoryPath(alias)) }  // best-effort: a leftover shows in the list as not announced
            throw error
        }
    }

    func setMainAddress(_ alias: RoomAlias) async throws(HaloError) {
        try await announce { Self.settingMain(alias, in: $0) }
    }

    /// Stops announcing the address, then takes it out of the directory: the other way round, the room would name an address that
    /// somebody else can take. An address on another server can only be unannounced.
    func removeAddress(_ alias: RoomAlias) async throws(HaloError) {
        try await announce { Self.removing(alias, from: $0) }
        guard let own = try? UserID(access.session().userId).serverName, alias.serverName == own else { return }
        let response = try await api.send(.delete, access, Self.directoryPath(alias))
        guard response.status == 200 || response.status == 404 else { throw ClientServerAPI.error(status: response.status, code: "ROOM_ALIAS_DELETE") }
    }

    /// Whether it was made now; `false` when it already led to this room.
    private func createInDirectory(_ alias: RoomAlias) async throws(HaloError) -> Bool {
        let response = try await api.send(.put, access, Self.directoryPath(alias), body: ["room_id": room.rawValue])
        switch (response.status, response.json?["errcode"] as? String) {
        case (200, _): return true
        case (409, _):
            let owner = try await api.send(.get, access, Self.directoryPath(alias))
            guard owner.status == 200, owner.json?["room_id"] as? String == room.rawValue else { throw .invalidInput("ADDRESS_TAKEN") }
            return false
        case (_, "M_EXCLUSIVE"): throw .invalidInput("ADDRESS_TAKEN")
        case (400, _): throw .invalidInput("ADDRESS_INVALID")
        case (let status, _): throw ClientServerAPI.error(status: status, code: "ROOM_ALIAS_CREATE")
        }
    }

    private func announce(_ change: ([String: Any]) -> [String: Any]?) async throws(HaloError) {
        guard let changed = change(try await content(Self.event) ?? [:]) else { return }
        try await write(Self.event, changed)
    }

    private static func directoryPath(_ alias: RoomAlias) -> String { "directory/room/\(ClientServerAPI.escape(alias.rawValue))" }

    // MARK: The event's content (`nil`: nothing to change)

    static func adding(_ alias: RoomAlias, to content: [String: Any]) -> [String: Any]? {
        guard let main = content["alias"] as? String, !main.isEmpty else { return settingMain(alias, in: content) }
        let others = content["alt_aliases"] as? [String] ?? []
        guard main != alias.rawValue, !others.contains(alias.rawValue) else { return nil }
        var changed = content
        changed["alt_aliases"] = others + [alias.rawValue]
        return changed
    }

    /// The address that was the main one stays announced.
    static func settingMain(_ alias: RoomAlias, in content: [String: Any]) -> [String: Any]? {
        let old = (content["alias"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        guard old != alias.rawValue else { return nil }
        var others = (content["alt_aliases"] as? [String] ?? []).filter { $0 != alias.rawValue }
        if let old, !others.contains(old) { others.insert(old, at: 0) }
        var changed = content
        changed["alias"] = alias.rawValue
        changed["alt_aliases"] = others.isEmpty ? nil : others
        return changed
    }

    static func removing(_ alias: RoomAlias, from content: [String: Any]) -> [String: Any]? {
        let others = content["alt_aliases"] as? [String] ?? [], isMain = content["alias"] as? String == alias.rawValue
        guard isMain || others.contains(alias.rawValue) else { return nil }
        var changed = content
        if isMain { changed["alias"] = nil }
        let left = others.filter { $0 != alias.rawValue }
        changed["alt_aliases"] = left.isEmpty ? nil : left
        return changed
    }
}
