import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// The signed-in account's room backgrounds, shared by the chat, its threads and the picker so a choice shows at once.
@MainActor @Observable
public final class RoomBackgroundStore {
    private var port: (any RoomBackgroundPort)?
    private var backgrounds: [String: RoomBackground] = [:]
    /// Nothing may be saved over an index that couldn't be read: that would drop every other room's choice.
    @ObservationIgnored private var loaded = false
    /// Tells a picture that finished after its account signed out, or after a newer choice for the room, that it is stale.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var latest: [String: Int] = [:]

    public init() {}

    public func attach(_ port: any RoomBackgroundPort) {
        detach()
        self.port = port
        try? loadIfNeeded(port)  // best-effort: rooms show the plain background, and the next change reads again and reports it
    }

    /// The account signed out: its backgrounds leave the screen and nothing more is written for it.
    public func detach() {
        port = nil
        backgrounds = [:]
        loaded = false
        latest = [:]
    }

    public func background(for room: RoomID) -> RoomBackground? { backgrounds[room.rawValue] }

    public func photoURL(_ name: String) -> URL? { port?.photoURL(name) }

    public func setScene(_ name: String, for room: RoomID) throws(HaloError) { try set(.scene(name), for: room) }

    /// Back to the plain background.
    public func clear(_ room: RoomID) throws(HaloError) {
        guard let port else { return }
        try loadIfNeeded(port)
        begin(room)
        guard backgrounds[room.rawValue] != nil else { return }
        try set(nil, for: room)
    }

    public func setPhoto(_ data: Data, for room: RoomID) async throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        let request = begin(room)
        let name = try await port.addPhoto(data)
        guard latest[room.rawValue] == request else { return port.removePhoto(name) }
        do {
            try set(.photo(name), for: room)
        } catch {
            port.removePhoto(name)
            throw error
        }
    }

    // MARK: Internals

    @discardableResult
    private func begin(_ room: RoomID) -> Int {
        generation += 1
        latest[room.rawValue] = generation
        return generation
    }

    private func loadIfNeeded(_ port: any RoomBackgroundPort) throws(HaloError) {
        guard !loaded else { return }
        backgrounds = try port.load()
        loaded = true
    }

    private func set(_ background: RoomBackground?, for room: RoomID) throws(HaloError) {
        guard let port else { throw .storage(.unavailable) }
        try loadIfNeeded(port)
        begin(room)
        let previous = backgrounds[room.rawValue]
        var next = backgrounds
        next[room.rawValue] = background
        try port.save(next)
        backgrounds = next
        if case .photo(let old) = previous, previous != background { port.removePhoto(old) }
    }
}
