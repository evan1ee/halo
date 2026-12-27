import Foundation
import HaloFoundation

/// Typed routes pushed onto Halo's single `NavigationStack`.
///
/// The room list ("Chats") is the only root; every other destination is pushed via `ChatsRoute` or presented
/// as a short-task sheet.
public enum ChatsRoute: Hashable, Codable, Sendable {
    case room(RoomID, focus: EventID? = nil)
    case roomInfo(RoomID)
    /// Room info on its Dashboard tab: what is still open in the chat.
    case roomDashboard(RoomID)
    /// A room's Badges page, from Room info (ADR-0033).
    case roomBadges(RoomID)
    /// The threads of a room, from Room info.
    case roomThreads(RoomID)
    /// A Matrix Space home / hierarchy screen.
    case space(RoomID)
    case thread(RoomID, rootEvent: EventID, focus: EventID? = nil)
    case settings
    case stickerLibrary
    /// The features that gather things from every chat: Media Gallery, Daylog, Cards, Badges and Points.
    case collections
    case globalMediaGallery
    /// LifeShare: today's signals, sharing and its settings (ADR-0029).
    case lifeShare
    /// The Card Collection: cards given and received, from every chat (ADR-0030).
    case cards
    /// What is due today, from every chat.
    case today
    /// Every checklist and to-do list, from every chat.
    case todos
    /// Every expense ledger, from every chat.
    case expenses
    /// The Badge Collection: the person's badges from every chat (ADR-0033).
    case badgeCollection
    /// Halo Coin's wallet (ADR-0032); reachable only from debug builds until the founder signs off its copy.
    case coin
    /// One Coin ledger with an entry marked, from a transfer notice's "View in Wallet"; debug builds only.
    case coinLedger(EventID, seq: Int64)
}

/// Pure navigation state machine for Halo's single `NavigationStack`.
///
/// Notification taps, `matrix:` / `matrix.to` links, search hits, Activity jumps, and state restoration all
/// route through `ChatsRouter` so pushes are never duplicated and left rooms are pruned on relaunch.
public struct ChatsRouter: Sendable, Equatable {
    public var path: [ChatsRoute]
    /// `true` on iPad: the path is the detail column of a split view, so opening a room or a top-level
    /// destination from the sidebar replaces the detail instead of stacking on it.
    public var replacesDetail: Bool

    public init(path: [ChatsRoute] = [], replacesDetail: Bool = false) {
        self.path = path
        self.replacesDetail = replacesDetail
    }

    /// Opens `room` (optionally focusing `focus`). Avoids pushing a duplicate room when it is already on top;
    /// if the same room is already on top with a different `focus`, replaces the top entry so the jump runs.
    public mutating func openRoom(_ room: RoomID, focus: EventID? = nil) {
        if case .room(let current, let currentFocus) = path.last, current == room {
            if focus != nil && focus != currentFocus {
                path[path.count - 1] = .room(room, focus: focus)
            }
            return
        }
        if replacesDetail { path.removeAll() }
        path.append(.room(room, focus: focus))
    }

    /// Opens the room info page for `room`, on its Dashboard tab if asked, deduplicating if already on top.
    /// On iPad (`replacesDetail`), keeps the room below when already viewing `room`; otherwise replaces the detail.
    public mutating func openRoomInfo(_ room: RoomID, dashboard: Bool = false) {
        let target = dashboard ? ChatsRoute.roomDashboard(room) : .roomInfo(room)
        guard path.last != target else { return }
        closeRoomInfo(room)
        if replacesDetail {
            if case .room(let current, _) = path.last, current == room {
                // Keep the open room beneath Room info so Back returns to it.
            } else {
                path.removeAll()
            }
        }
        path.append(target)
    }

    /// Back from the room info page of `room` to what is under it.
    public mutating func closeRoomInfo(_ room: RoomID) {
        if path.last == .roomInfo(room) || path.last == .roomDashboard(room) { path.removeLast() }
    }

    /// Opens a thread rooted at `rootEvent` in `room`, deduplicating if already on top.
    /// The same thread already on top with another `focus` is replaced, so the jump runs.
    public mutating func openThread(room: RoomID, rootEvent: EventID, focus: EventID? = nil) {
        let target = ChatsRoute.thread(room, rootEvent: rootEvent, focus: focus)
        guard path.last != target else { return }
        if case .thread(room, rootEvent, _) = path.last {
            if focus != nil { path[path.count - 1] = target }
            return
        }
        path.append(target)
    }

    /// Pushes a destination onto the stack if it is not already the top route.
    public mutating func push(_ route: ChatsRoute) {
        switch route {
        case .room(let room, let focus):
            openRoom(room, focus: focus)
        case .roomInfo(let room):
            openRoomInfo(room)
        case .roomDashboard(let room):
            openRoomInfo(room, dashboard: true)
        case .roomBadges, .roomThreads, .space:
            guard path.last != route else { return }
            path.append(route)
        case .thread(let room, let rootEvent, let focus):
            openThread(room: room, rootEvent: rootEvent, focus: focus)
        case .settings, .stickerLibrary, .collections, .globalMediaGallery, .lifeShare, .cards, .today, .todos, .expenses, .badgeCollection, .coin, .coinLedger:
            guard path.last != route else { return }
            // iPad: the sidebar's row, tapped with one of its features open, goes back to the page instead of stacking a second.
            if replacesDetail, route == .collections { path.removeAll() }
            // A destination opened from the sidebar replaces a room; one opened from another destination (Settings →
            // Stickers) stacks on it.
            if replacesDetail, case .room = path.last { path.removeAll() }
            path.append(route)
        }
    }

    /// Shows the Today page from outside the app: back to it when it is already under something else.
    public mutating func openToday() {
        if let index = path.lastIndex(of: .today) {
            path.removeSubrange((index + 1)...)
        } else {
            push(.today)
        }
    }

    public mutating func popToRoot() {
        path.removeAll()
    }

    /// Removes all routes belonging to `room` (e.g. after leaving the room from its info page).
    public mutating func removeRoom(_ room: RoomID) {
        path.removeAll { route in
            switch route {
            case .room(let id, _), .roomInfo(let id), .roomDashboard(let id), .roomBadges(let id), .roomThreads(let id), .space(let id), .thread(let id, _, _):
                return id == room
            case .settings, .stickerLibrary, .collections, .globalMediaGallery, .lifeShare, .cards, .today, .todos, .expenses, .badgeCollection, .coin, .coinLedger:
                return false
            }
        }
    }

    /// Removes `.room`, `.roomInfo`, and `.thread` entries whose room is no longer joined (for state restoration).
    /// Non-room destinations (Settings, Stickers, Activity, Media Gallery) are preserved.
    public mutating func pruneInvalidRooms(joinedRoomIDs: Set<RoomID>) {
        path.removeAll { route in
            switch route {
            case .room(let room, _), .roomInfo(let room), .roomDashboard(let room), .roomBadges(let room), .roomThreads(let room), .thread(let room, _, _):
                return !joinedRoomIDs.contains(room)
            case .space, .settings, .stickerLibrary, .collections, .globalMediaGallery, .lifeShare, .cards, .today, .todos, .expenses, .badgeCollection, .coin, .coinLedger:
                return false
            }
        }
    }

    /// Encodes `path` for `@SceneStorage` persistence.
    public func encodePath() -> Data? {
        try? JSONEncoder().encode(path)
    }

    /// Restores `path` from `@SceneStorage` data; invalid or corrupt data leaves `path` unchanged.
    public mutating func restorePath(from data: Data?) {
        guard let data, let decoded = try? JSONDecoder().decode([ChatsRoute].self, from: data) else { return }
        path = decoded
    }
}

/// Decides whether Room info docks as a third inspector column on regular-width iPad or pushes as a page on the navigation stack.
public enum RoomInfoPresentation: Equatable, Sendable {
    case page
    case inspector

    public static func style(isPad: Bool, regularWidth: Bool) -> Self {
        isPad && regularWidth ? .inspector : .page
    }
}

/// What the trailing third-column inspector holds on regular-width iPad / Mac.
public enum DetailInspectorDestination: Equatable, Hashable, Sendable {
    case roomInfo(RoomID)
    /// Room info on its Dashboard tab.
    case roomDashboard(RoomID)
    case thread(room: RoomID, rootEvent: EventID, focus: EventID? = nil)

    public var roomID: RoomID {
        switch self {
        case .roomInfo(let room), .roomDashboard(let room), .thread(let room, _, _): room
        }
    }
}

/// Keeps the trailing inspector synchronized with the active detail route.
public enum DetailInspectorPolicy {
    public static func updated(_ current: DetailInspectorDestination?, for path: [ChatsRoute]) -> DetailInspectorDestination? {
        guard let current else { return nil }
        guard case .room(let room, _) = path.last else { return nil }
        switch current {
        case .roomInfo:
            return .roomInfo(room)
        case .roomDashboard:
            return .roomDashboard(room)
        case .thread(let threadRoom, _, _):
            return threadRoom == room ? current : nil
        }
    }
}

/// Pure keyboard-traversal policy for stepping between chats in the visible sidebar list.
public enum RoomNavigationPolicy {
    public static func adjacentRoom(in ids: [RoomID], current: RoomID?, delta: Int) -> RoomID? {
        guard !ids.isEmpty, delta != 0 else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else {
            return delta > 0 ? ids.first : ids.last
        }
        let target = min(max(index + delta, ids.startIndex), ids.index(before: ids.endIndex))
        return target == index ? nil : ids[target]
    }
}
