import HaloDomain
import SwiftUI

/// What the keyboard shortcuts call in the front window. Set by `RootView` as a focused scene value.
struct ShortcutActions {
    var hasOpenRoom: Bool
    var newChat: @MainActor () -> Void
    var openSettings: @MainActor () -> Void
    /// ⌘F: the open chat's search, or the chat list's when no chat is open.
    var search: @MainActor () -> Void
    /// ⌘I: Room info of the open chat (the inspector on a regular-width iPad, a page elsewhere).
    var toggleRoomInfo: @MainActor () -> Void
    var setFilter: @MainActor (RoomListFilter) -> Void
}

private struct ShortcutActionsKey: FocusedValueKey { typealias Value = ShortcutActions }

extension FocusedValues {
    var haloShortcuts: ShortcutActions? {
        get { self[ShortcutActionsKey.self] }
        set { self[ShortcutActionsKey.self] = newValue }
    }
}

/// Every keyboard shortcut of the app, in one command set: ⌘N new chat, ⌘, Settings, ⌘F search, ⌘I Room info, ⌘1–⌘6
/// the chat-list filters. Shortcuts on views only fire in the focused column or while a menu is open.
struct HaloCommands: Commands {
    @FocusedValue(\.haloShortcuts) private var actions

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New chat") { actions?.newChat() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(actions == nil)
            Button("Search") { actions?.search() }
                .keyboardShortcut("f", modifiers: .command)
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
        CommandMenu(String(localized: "Filter")) {
            ForEach(Array(RootView.filterOptions.enumerated()), id: \.element.title) { index, option in
                Button(option.title) { actions?.setFilter(option.filter) }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                    .disabled(actions == nil)
            }
        }
    }
}
