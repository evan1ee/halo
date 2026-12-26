import HaloApplication
import HaloDomain
import SwiftUI

/// Gives the Today widget what is due for the account on screen, and opens the Today page when the widget is tapped (ADR-0045).
struct TodayWidgetModifier: ViewModifier {
    let root: AppRoot
    @Environment(\.scenePhase) private var scenePhase

    private struct Inputs: Equatable {
        let account: String?
        let wantsTitles: Bool
        let appLockEnabled: Bool
        let due: TodayWidgetPublisher.Due?
        /// Coming to the front publishes again: titles that couldn't be written while the phone was locked, or a copy that got old.
        let isActive: Bool
    }

    private var inputs: Inputs {
        var account: String?
        if case .signedIn = root.auth.screen { account = root.accountHash.value }
        let isKnown = root.dueTodos.content == .loaded && root.reminders.isLoaded
        return Inputs(
            account: account, wantsTitles: root.preferences.todosInWidgets, appLockEnabled: root.appLock.isEnabled,
            due: isKnown ? .init(todos: root.dueTodos.todos, reminders: root.reminders.reminders) : nil, isActive: scenePhase == .active)
    }

    func body(content: Content) -> some View {
        content
            .task(id: inputs) {
                let inputs = inputs
                // Not signed in says nothing about the copy: a launch passes through here too, and signing out deletes it.
                guard let account = inputs.account else { return }
                await root.services.todayWidget.update(
                    account: account, wantsTitles: inputs.wantsTitles, appLockEnabled: inputs.appLockEnabled, due: inputs.due)
            }
            .onOpenURL { url in if url == WidgetLink.today { root.openChat.wantsToday = true } }
    }
}
