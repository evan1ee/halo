import FeatureToday
import Foundation
import HaloDomain
import HaloFoundation
import SwiftUI

/// The Today page's wiring: it reads what other features already hold for the signed-in account.
extension AppRoot {
    /// How many to-dos and reminders are due by the end of today, for the chat list.
    var dueToday: Int { TodayAgenda(todos: dueTodos.todos, reminders: reminders.reminders, now: Date()).dueCount }

    func makeToday() -> TodayViewModel {
        TodayViewModel(todos: dueTodos, reminders: reminders, environment: TodayEnvironment(
            chatName: { [roomList] in roomList.roomName(for: $0) },
            waitingCards: { [waitingCards] in waitingCards.count },
            mentions: { [roomList] in
                roomList.allJoinedRows.compactMap { row in
                    guard case .mentions(let count) = row.display else { return nil }
                    return TodayMention(room: row.id, name: row.name, count: count)
                }
            }))
    }
}

struct TodayScreen: View {
    @State private var model: TodayViewModel
    let open: @MainActor (TodayDestination) -> Void

    init(root: AppRoot, open: @escaping @MainActor (TodayDestination) -> Void) {
        _model = State(initialValue: root.makeToday())
        self.open = open
    }

    var body: some View { TodayView(model: model, open: open) }
}
