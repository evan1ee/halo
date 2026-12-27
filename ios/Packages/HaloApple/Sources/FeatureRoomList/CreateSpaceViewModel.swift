import Foundation
import HaloDomain
import HaloFoundation
import Observation

/// Drives the "New space" creation sheet.
@MainActor @Observable
public final class CreateSpaceViewModel {
    private let port: any SpacePort
    private let onCreated: @MainActor (RoomID) -> Void

    public var name = ""
    public var topic = ""
    public var isPublic = false
    public var inviteInput = ""
    public private(set) var isCreating = false
    public private(set) var errorMessage: String?

    public init(port: any SpacePort, onCreated: @escaping @MainActor (RoomID) -> Void) {
        self.port = port
        self.onCreated = onCreated
    }

    public var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var trimmedTopic: String? {
        let value = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    public var canCreate: Bool {
        !trimmedName.isEmpty && !isCreating
    }

    public func parsedInvites() throws(HaloError) -> [UserID] {
        let tokens = inviteInput
            .components(separatedBy: CharacterSet(charactersIn: ", \n\t"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var users: [UserID] = []
        for token in tokens {
            do {
                users.append(try UserID(token))
            } catch {
                throw .invalidInput("INVITE_USER_ID")
            }
        }
        return users
    }

    @discardableResult
    public func create() async -> RoomID? {
        guard canCreate else { return nil }
        isCreating = true
        errorMessage = nil
        defer { isCreating = false }
        let invites: [UserID]
        do throws(HaloError) {
            invites = try parsedInvites()
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .manageSpace)
            return nil
        }
        do throws(HaloError) {
            let spaceID = try await port.createSpace(
                name: trimmedName,
                topic: trimmedTopic,
                isPublic: isPublic,
                invite: invites
            )
            onCreated(spaceID)
            return spaceID
        } catch {
            errorMessage = HaloErrorCopy.message(for: error, during: .manageSpace)
            return nil
        }
    }
}
