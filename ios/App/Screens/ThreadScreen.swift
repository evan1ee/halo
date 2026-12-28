import FeatureTimeline
import HaloDesignSystem
import HaloFoundation
import SwiftUI

/// Focused thread timeline pushed on the single `NavigationStack`, or docked inside the trailing inspector on iPad / Mac.
struct ThreadScreen: View {
    @State private var model: TimelineViewModel
    private let root: AppRoot
    private let room: RoomID
    private let onSwitchToInfo: (@MainActor () -> Void)?
    private let onClose: (@MainActor () -> Void)?

    init(
        root: AppRoot,
        room: RoomID,
        rootEvent: EventID,
        jumpTo: EventID? = nil,
        onSwitchToInfo: (@MainActor () -> Void)? = nil,
        onClose: (@MainActor () -> Void)? = nil
    ) {
        self.root = root
        self.room = room
        self.onSwitchToInfo = onSwitchToInfo
        self.onClose = onClose
        let timeline = root.makeTimeline(room: room, threadRoot: rootEvent)
        timeline.navigation.initialEvent = jumpTo
        _model = State(initialValue: timeline)
    }

    var body: some View {
        TimelineView(model: model, backdrop: root.roomBackgrounds.backdrop(for: room), showsPinnedBanner: false)
            .environment(\.haloBubbleTheme, root.roomBackgrounds.bubbleTheme(for: room) ?? root.preferences.messageColors)
            .navigationTitle("Thread")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                if let onSwitchToInfo {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { onSwitchToInfo() } label: {
                            Label("Chat info", systemImage: "info.circle")
                        }
                        #if os(iOS)
                        .hoverEffect(.highlight)
                        #endif
                        .accessibilityIdentifier("thread-switch-to-info")
                    }
                }
                if let onClose {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { onClose() } label: {
                            Label("Close thread", systemImage: "xmark")
                        }
                        #if os(iOS)
                        .hoverEffect(.highlight)
                        #endif
                        .accessibilityIdentifier("thread-close")
                    }
                }
            }
    }
}
