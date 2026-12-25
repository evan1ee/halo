import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Another person's profile: avatar, name, user ID, message, ignore, copy ID.
@MainActor @Observable
public final class UserProfileViewModel: Identifiable {
    public enum Content: Equatable {
        case loading
        case loaded(UserProfile, isIgnored: Bool)
        case failed(String)
    }

    public private(set) var content: Content = .loading
    public private(set) var actionError: String?
    public private(set) var isWorking = false
    /// `true` for the signed-in user: no message or ignore actions.
    public let isMe: Bool
    public let userID: UserID
    /// The member's known avatar, if any; loaded via `avatarData()`.
    public let avatar: MediaRef?
    /// The `matrix.to` permalink for this person.
    public var shareURL: URL? { MentionFormatter.matrixToURL(for: userID) }

    private let profiles: any ProfilePort
    private let chats: any ChatCreationPort
    private let fallbackName: String?
    private let media: MediaLoader?
    private let onOpenRoom: @MainActor (RoomID) -> Void
    private let onIgnoreChanged: (@Sendable () async -> Void)?
    private let makeReport: (@MainActor (_ displayName: String) -> ReportModel?)?

    public var canReport: Bool { !isMe && makeReport != nil }

    public func makeReportModel(displayName: String) -> ReportModel? {
        guard !isMe else { return nil }
        return makeReport?(displayName)
    }

    public init(
        profiles: any ProfilePort, chats: any ChatCreationPort, user: UserID, roomDisplayName: String?, isMe: Bool,
        avatar: MediaRef? = nil, media: MediaLoader? = nil,
        onIgnoreChanged: (@Sendable () async -> Void)? = nil,
        makeReport: (@MainActor (_ displayName: String) -> ReportModel?)? = nil,
        onOpenRoom: @escaping @MainActor (RoomID) -> Void
    ) {
        self.profiles = profiles
        self.chats = chats
        self.userID = user
        self.fallbackName = roomDisplayName
        self.isMe = isMe
        self.avatar = avatar
        self.media = media
        self.onIgnoreChanged = onIgnoreChanged
        self.makeReport = makeReport
        self.onOpenRoom = onOpenRoom
    }

    /// Loads the profile avatar thumbnail; `nil` when absent, without a loader, or on failure (the view keeps the initial).
    public func avatarData() async -> Data? {
        guard let avatar, let media else { return nil }
        return try? await media.thumbnail(avatar, width: 160, height: 160)  // best-effort: a picture that can't load shows its placeholder; nothing changes
    }

    /// Loads the profile and whether the user is ignored. A profile that can't be fetched still shows the name known from the room.
    public func load() async {
        let ignored = (try? await profiles.ignoredUsers())?.contains(userID) ?? false  // best-effort: a read or a cache; a miss changes nothing the person sees
        do throws(HaloError) {
            content = .loaded(try await profiles.profile(of: userID), isIgnored: ignored)
        } catch {
            if let fallbackName { content = .loaded(UserProfile(userID: userID, displayName: fallbackName), isIgnored: ignored) } else { content = .failed(HaloErrorCopy.message(for: error, during: .viewProfile)) }
        }
    }

    public func toggleIgnore() async {
        guard case .loaded(let profile, let ignored) = content, !isMe, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do throws(HaloError) {
            if ignored { try await profiles.unignore(userID) } else { try await profiles.ignore(userID) }
            content = .loaded(profile, isIgnored: !ignored)
            actionError = nil
            await onIgnoreChanged?()
        } catch { actionError = HaloErrorCopy.message(for: error, during: .viewProfile) }
    }

    public func message() async {
        guard !isMe, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do throws(HaloError) {
            let room = try await chats.startDirectChat(with: userID)
            actionError = nil
            onOpenRoom(room)
        } catch { actionError = HaloErrorCopy.message(for: error, during: .viewProfile) }
    }
}
