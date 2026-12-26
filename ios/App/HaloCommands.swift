import HaloDomain
import SwiftUI

/// What the keyboard shortcuts call in the front window. Set by `RootView` as a focused scene value.
struct ShortcutActions {
    var hasOpenRoom: Bool
    var quickSwitcher: @MainActor () -> Void
    var newChat: @MainActor () -> Void
    var openSettings: @MainActor () -> Void
    /// ⌘F: the open chat's search, or the chat list's when no chat is open.
    var search: @MainActor () -> Void
    /// ⌘⇧F: always focuses global chat/message search in the sidebar.
    var globalSearch: @MainActor () -> Void
    /// ⌘I: Room info of the open chat (the inspector on a regular-width iPad / Mac, a page elsewhere).
    var toggleRoomInfo: @MainActor () -> Void
    /// ⌃⌘S: toggles sidebar visibility on regular-width iPad / Mac.
    var toggleSidebar: @MainActor () -> Void
    /// ⌥↑ / ⌥↓: steps to the previous or next chat in the visible list.
    var selectAdjacentRoom: @MainActor (Int) -> Void
    /// ⌥⇧↑ / ⌥⇧↓: jumps to the previous or next unread chat in the visible list.
    var selectAdjacentUnread: @MainActor (Int) -> Void
    /// ⌘⇧R: marks the open chat read or unread.
    var toggleCurrentRead: @MainActor () -> Void
    /// ⌘⇧M: toggles mute on the open chat.
    var toggleCurrentMute: @MainActor () -> Void
    var setFilter: @MainActor (RoomListFilter) -> Void
}

private struct ShortcutActionsKey: FocusedValueKey { typealias Value = ShortcutActions }

extension FocusedValues {
    var haloShortcuts: ShortcutActions? {
        get { self[ShortcutActionsKey.self] }
        set { self[ShortcutActionsKey.self] = newValue }
    }
}

/// Every keyboard shortcut of the app, in one command set: ⌘K Quick Switcher, ⌘N new chat, ⌘, Settings,
/// ⌘F search, ⌘⇧F search all chats, ⌘I Room info, ⌃⌘S sidebar, ⌥↑/↓ chat stepping, ⌘⇧R read/unread,
/// ⌘⇧M mute, and ⌘1–⌘6 chat-list filters.
struct HaloCommands: Commands {
    @FocusedValue(\.haloShortcuts) private var actions

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Quick Switcher") { actions?.quickSwitcher() }
                .keyboardShortcut("k", modifiers: .command)
                .disabled(actions == nil)
            Button("New chat") { actions?.newChat() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(actions == nil)
            Divider()
            Button("Search") { actions?.search() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(actions == nil)
            Button("Search all chats") { actions?.globalSearch() }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(actions == nil)
            Button("Room info") { actions?.toggleRoomInfo() }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(actions?.hasOpenRoom != true)
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings") { actions?.openSettings() }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(actions == nil)
        }
        // Replacing: next to the system's own sidebar command, which has the same shortcut, UIKit throws when it builds the menu.
        CommandGroup(replacing: .sidebar) {
            Button("Toggle Sidebar") { actions?.toggleSidebar() }
                .keyboardShortcut("s", modifiers: [.command, .control])
                .disabled(actions == nil)
        }
        CommandMenu(String(localized: "Chat")) {
            Button("Previous Chat") { actions?.selectAdjacentRoom(-1) }
                .keyboardShortcut(.upArrow, modifiers: .option)
                .disabled(actions == nil)
            Button("Next Chat") { actions?.selectAdjacentRoom(1) }
                .keyboardShortcut(.downArrow, modifiers: .option)
                .disabled(actions == nil)
            Button("Previous Unread Chat") { actions?.selectAdjacentUnread(-1) }
                .keyboardShortcut(.upArrow, modifiers: [.option, .shift])
                .disabled(actions == nil)
            Button("Next Unread Chat") { actions?.selectAdjacentUnread(1) }
                .keyboardShortcut(.downArrow, modifiers: [.option, .shift])
                .disabled(actions == nil)
            Divider()
            Button("Toggle Read Status") { actions?.toggleCurrentRead() }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(actions?.hasOpenRoom != true)
            Button("Toggle Mute") { actions?.toggleCurrentMute() }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(actions?.hasOpenRoom != true)
        }
        CommandMenu(String(localized: "Filter")) {
            ForEach(Array(RootView.filterOptions.enumerated()), id: \.element.title) { index, option in
                Button(option.title) { actions?.setFilter(option.filter) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    .disabled(actions == nil)
            }
        }
    }
}
