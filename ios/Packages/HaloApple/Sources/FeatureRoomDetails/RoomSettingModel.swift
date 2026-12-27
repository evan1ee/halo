import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// One setting of a chat that every member shares. What is shown is what the server has: read when the page opens, and a change
/// shows only once the server took it.
@MainActor @Observable
final class RoomSettingModel<Value: Sendable & Hashable> {
    enum Content: Equatable {
        case loading
        case loaded(Value)
        case failed(String)
    }

    private(set) var content = Content.loading
    /// The value on its way to the server.
    private(set) var saving: Value?
    private(set) var error: String?

    private let read: @MainActor () async throws(HaloError) -> Value
    private let write: @MainActor (Value) async throws(HaloError) -> Void
    private let activity: HaloErrorCopy.Activity

    init(
        activity: HaloErrorCopy.Activity = .changeRoomAccess,
        read: @escaping @MainActor () async throws(HaloError) -> Value,
        write: @escaping @MainActor (Value) async throws(HaloError) -> Void
    ) {
        self.activity = activity
        self.read = read
        self.write = write
    }

    var value: Value? { if case .loaded(let value) = content { value } else { nil } }

    func load() async {
        do throws(HaloError) {
            content = .loaded(try await read())
        } catch {
            guard !Task.isCancelled, value == nil else { return }
            content = .failed(HaloErrorCopy.message(for: error, during: activity))
        }
    }

    /// Replaces what is shown with `new`. When the server has something else by now, nothing is written: the person chose
    /// against the old value, and a rule they never saw must not be lost.
    func change(to new: Value) async {
        guard let shown = value, shown != new, saving == nil else { return }
        saving = new
        error = nil
        defer { saving = nil }
        do throws(HaloError) {
            let current = try await read()
            guard current == shown else {
                content = .loaded(current)
                throw .invalidInput("CHANGED_MEANWHILE")
            }
            try await write(new)
            content = .loaded(new)
        } catch {
            self.error = HaloErrorCopy.message(for: error, during: activity)
            // The answer can be lost after the server took the change.
            if error.isRetryable, let current = try? await read() { content = .loaded(current) }  // best-effort: what was shown stays when offline
        }
    }

    func dismissError() { error = nil }
}
