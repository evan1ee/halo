import FeatureTimeline
import HaloFoundation
import SwiftUI

/// Focused thread timeline pushed on the single `NavigationStack`.
struct ThreadScreen: View {
    @State private var model: TimelineViewModel
    private let root: AppRoot
    private let room: RoomID

    init(root: AppRoot, room: RoomID, rootEvent: EventID, jumpTo: EventID? = nil) {
        self.root = root
        self.room = room
        let timeline = root.makeTimeline(room: room, threadRoot: rootEvent)
        timeline.navigation.initialEvent = jumpTo
        _model = State(initialValue: timeline)
    }

    var body: some View {
        TimelineView(model: model, backdrop: root.roomBackgrounds.backdrop(for: room), showsPinnedBanner: false)
            .navigationTitle("Thread")
            .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    }
}
