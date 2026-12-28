import Foundation
import Observation

/// What the profile settings screen needs from the app; closures keep this package free of the domain.
public struct ProfileSettingsActions: Sendable {
    public let loadName: @Sendable () async -> String?
    public let saveName: @Sendable (String) async -> Bool
    public let loadIgnored: @Sendable () async -> [String]?
    public let unignore: @Sendable (String) async -> Bool
    /// The avatar's image bytes; `nil` when there is none.
    public let loadAvatar: @Sendable () async -> Data?
    /// Shrinks and uploads a picked photo; `false` when it isn't an image or the upload failed.
    public let setAvatar: @Sendable (Data) async -> Bool
    public let removeAvatar: @Sendable () async -> Bool
    /// The signed-in Matrix ID, shown so the user can tell others how to find them; `nil` hides it.
    public let userID: String?

    /// What the device saw last, shown while the server is asked.
    public var cached = CachedProfile()

    /// The status section's calls; `nil` when the app offers no status.
    public var status: ProfileStatusActions?

    public init(
        loadName: @escaping @Sendable () async -> String?, saveName: @escaping @Sendable (String) async -> Bool,
        loadIgnored: @escaping @Sendable () async -> [String]?, unignore: @escaping @Sendable (String) async -> Bool,
        loadAvatar: @escaping @Sendable () async -> Data? = { nil }, setAvatar: @escaping @Sendable (Data) async -> Bool = { _ in false },
        removeAvatar: @escaping @Sendable () async -> Bool = { false }, userID: String? = nil
    ) {
        self.userID = userID
        self.loadAvatar = loadAvatar
        self.setAvatar = setAvatar
        self.removeAvatar = removeAvatar
        self.loadName = loadName
        self.saveName = saveName
        self.loadIgnored = loadIgnored
        self.unignore = unignore
    }
}

/// The signed-in user's profile as the device last saw it.
public struct CachedProfile: Sendable, Equatable {
    public var name: String?
    public var avatar: Data?
    /// `nil` when it was never read, or the server keeps none.
    public var status: ProfileStatusActions.Current?

    public init(name: String? = nil, avatar: Data? = nil, status: ProfileStatusActions.Current? = nil) {
        self.name = name
        self.avatar = avatar
        self.status = status
    }
}

/// The signed-in user's current status emoji.
public struct ProfileStatusActions: Sendable {
    /// `.unsupported` hides the section: the server has nowhere to keep a status, or it couldn't be read.
    public enum Current: Sendable, Equatable { case unsupported, status(String?, until: Date?) }
    public let load: @Sendable () async -> Current
    /// Sets the status and when it ends; a `nil` emoji clears it. `false` when the server didn't take it.
    public let save: @Sendable (String?, _ until: Date?) async -> Bool

    public init(load: @escaping @Sendable () async -> Current, save: @escaping @Sendable (String?, _ until: Date?) async -> Bool) {
        self.load = load
        self.save = save
    }
}

/// How long a chosen status lasts.
public enum StatusDuration: CaseIterable, Sendable {
    case never, halfHour, hour, today

    /// When it ends if chosen at `time`; `nil` for never.
    public func end(from time: Date, calendar: Calendar) -> Date? {
        switch self {
        case .never: nil
        case .halfHour: time.addingTimeInterval(30 * 60)
        case .hour: time.addingTimeInterval(60 * 60)
        case .today: calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: time))
        }
    }
}

/// Own display name and the ignored users list.
@MainActor @Observable
public final class ProfileSettingsModel {
    public var name = ""
    public private(set) var savedName = ""
    public private(set) var ignored: [String] = []
    public private(set) var isLoaded = false
    /// The current avatar image; `nil` shows a placeholder.
    public private(set) var avatar: Data?
    public private(set) var message: String?
    public private(set) var status: String?
    public private(set) var statusEnd: Date?
    public private(set) var offersStatus = false

    private let actions: ProfileSettingsActions
    /// How often the user has changed each while the page was open.
    private var statusChanges = 0
    private var photoChanges = 0

    private let now: @Sendable () -> Date

    public init(actions: ProfileSettingsActions, now: @escaping @Sendable () -> Date = { Date() }) {
        self.actions = actions
        self.now = now
        name = actions.cached.name ?? ""
        savedName = name
        avatar = actions.cached.avatar
        show(actions.cached.status)
    }

    public func load() async {
        // The page is usable while this runs, and the answers were asked for before anything the user changes meanwhile.
        let before = (status: statusChanges, photo: photoChanges)
        // Each is asked for at once: none waits behind a slower one.
        async let loadedStatus = actions.status?.load()
        async let loadedAvatar = actions.loadAvatar()
        async let loadedIgnored = actions.loadIgnored()
        guard let current = await actions.loadName() else { message = String(localized: "Your profile couldn't be loaded.", bundle: .module); return }
        if name == savedName { name = current }  // not over one being typed
        savedName = current
        ignored = await loadedIgnored ?? []
        let photo = await loadedAvatar, serverStatus = await loadedStatus
        if photoChanges == before.photo { avatar = photo }
        if statusChanges == before.status { show(serverStatus) }
        isLoaded = true
        message = nil
    }

    private func show(_ loaded: ProfileStatusActions.Current?) {
        if case .status(let current, let end)? = loaded {
            let ended = end.map { $0 <= now() } ?? false
            status = ended ? nil : current
            statusEnd = ended ? nil : end
            offersStatus = true
        } else {
            offersStatus = false
        }
    }

    public var canSave: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return isLoaded && !trimmed.isEmpty && trimmed != savedName
    }

    public func save() async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSave else { return }
        if await actions.saveName(trimmed) {
            savedName = trimmed
            name = trimmed
            message = String(localized: "Saved.", bundle: .module)
        } else { message = String(localized: "That couldn't be saved. Check your connection and try again.", bundle: .module) }
    }

    public func choosePhoto(_ data: Data) async {
        if await actions.setAvatar(data) {
            photoChanges += 1
            avatar = await actions.loadAvatar() ?? data
            message = String(localized: "Photo updated.", bundle: .module)
        } else { message = String(localized: "That photo couldn't be used. Try another one.", bundle: .module) }
    }

    public func removePhoto() async {
        if await actions.removeAvatar() {
            photoChanges += 1
            avatar = nil
            message = String(localized: "Photo removed.", bundle: .module)
        } else { message = String(localized: "That couldn't be removed. Try again.", bundle: .module) }
    }

    /// Shows the new status only once the server has it.
    public func setStatus(_ emoji: String?, for duration: StatusDuration = .never, calendar: Calendar = .current) async {
        guard let save = actions.status?.save else { return }
        let end = emoji == nil ? nil : duration.end(from: now(), calendar: calendar)
        if await save(emoji, end) {
            statusChanges += 1
            status = emoji
            statusEnd = end
            message = nil
        } else { message = String(localized: "That couldn't be saved. Check your connection and try again.", bundle: .module) }
    }

    public func unignore(_ user: String) async {
        if await actions.unignore(user) {
            ignored.removeAll { $0 == user }
            message = nil
        } else { message = String(localized: "That didn't work. Try again.", bundle: .module) }
    }
}
