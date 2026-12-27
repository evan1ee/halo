import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// The addresses of one chat. The list is what the server has, read again after every change.
@MainActor @Observable
final class RoomAddressesModel {
    enum Content: Equatable {
        case loading
        case loaded(RoomAddresses)
        case failed(String)
    }
    enum Change: Equatable {
        case adding
        case changing(RoomAlias)
    }

    private(set) var content = Content.loading
    /// The change on its way to the server.
    private(set) var change: Change?
    private(set) var error: String?
    /// The server new addresses are made on: the user's own.
    let server: String

    private let port: any RoomAdminPort
    private let room: RoomID

    init(port: any RoomAdminPort, room: RoomID, server: String) {
        self.port = port
        self.room = room
        self.server = server
    }

    func load() async {
        do throws(HaloError) {
            content = .loaded(try await port.addresses(of: room))
        } catch {
            guard !Task.isCancelled else { return }
            if case .loaded = content { self.error = HaloErrorCopy.message(for: error, during: .changeRoomAddress) } else {
                content = .failed(HaloErrorCopy.message(for: error, during: .changeRoomAddress))
            }
        }
    }

    /// Returns whether the address was added, so the field can be cleared.
    func add(_ text: String) async -> Bool {
        await perform(.adding) { [port, room, server] () async throws(HaloError) in
            try await port.addAddress(try RoomAddresses.alias(typed: text, server: server), to: room)
        }
    }

    func makeMain(_ alias: RoomAlias) async {
        _ = await perform(.changing(alias)) { [port, room] () async throws(HaloError) in try await port.setMainAddress(alias, of: room) }
    }

    func remove(_ alias: RoomAlias) async {
        _ = await perform(.changing(alias)) { [port, room] () async throws(HaloError) in try await port.removeAddress(alias, from: room) }
    }

    private func perform(_ change: Change, _ send: () async throws(HaloError) -> Void) async -> Bool {
        guard self.change == nil else { return false }
        self.change = change
        error = nil
        defer { self.change = nil }
        var failure: HaloError?
        do throws(HaloError) { try await send() } catch { failure = error }
        // Also after a failure: a change can have been taken in part, or its answer lost.
        await load()
        if let failure { error = HaloErrorCopy.message(for: failure, during: .changeRoomAddress) }
        return failure == nil
    }

    func dismissError() { error = nil }
}
