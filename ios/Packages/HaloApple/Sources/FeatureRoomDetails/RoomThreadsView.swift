import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// A chat's threads: who started each, what about, and the latest reply. A tap opens the thread.
public struct RoomThreadsView: View {
    @State private var model: RoomThreadsViewModel
    private let onOpen: @MainActor (EventID) -> Void

    public init(model: RoomThreadsViewModel, onOpen: @escaping @MainActor (EventID) -> Void) {
        _model = State(initialValue: model)
        self.onOpen = onOpen
    }

    public var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if let error = model.error, !model.threads.isEmpty {
                    ErrorState(layout: .inline, title: String(localized: "Couldn't load threads", bundle: .module), message: error) {
                        Task { await model.load() }
                    }
                    .padding(.horizontal, HaloSpacing.l)
                }
                ForEach(model.threads) { thread in
                    Button { onOpen(thread.id) } label: {
                        RoomThreadRow(thread: thread) { await model.avatarData($0) }
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("room-thread")
                }
                if model.hasMore, !model.threads.isEmpty { moreRow }
            }
            .padding(.vertical, HaloSpacing.s)
        }
        .haloTopFade()
        .accessibilityIdentifier("room-threads")
        .overlay {
            if model.threads.isEmpty {
                if let error = model.error {
                    ErrorState(title: String(localized: "Couldn't load threads", bundle: .module), message: error) {
                        Task { await model.load() }
                    }
                } else if model.hasLoaded {
                    EmptyState(
                        icon: "bubble.left.and.text.bubble.right",
                        title: String(localized: "No threads yet", bundle: .module),
                        message: String(localized: "Touch and hold a message and choose Reply in thread to start one.", bundle: .module)
                    )
                } else {
                    LoadingState(.rows(count: 6)).padding(.horizontal, HaloSpacing.l)
                }
            }
        }
        .haloLoadingFade(!model.hasLoaded && model.error == nil)
        .navigationTitle(String(localized: "Threads", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .task { await model.load() }
        .refreshable { await model.load() }
    }

    private var moreRow: some View {
        Group {
            if model.error != nil {
                Button(String(localized: "Load more", bundle: .module)) { Task { await model.loadMore() } }
            } else {
                ProgressView().accessibilityLabel(String(localized: "Loading more threads", bundle: .module))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, HaloSpacing.m)
        // A short page can leave this row on screen, where it doesn't appear again: the count asks for the next one.
        .task(id: "\(model.threads.count)-\(model.isLoading)") {
            if model.error == nil { await model.loadMore() }
        }
    }
}

private struct RoomThreadRow: View {
    let thread: RoomThread
    let loadAvatar: (MediaRef) async -> Data?

    var body: some View {
        HStack(alignment: .top, spacing: HaloSpacing.m) {
            AvatarLoader(name: thread.root.name, ref: thread.root.senderAvatar, size: 36) { await loadAvatar($0) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                HStack(alignment: .firstTextBaseline) {
                    Text(thread.root.name)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: HaloSpacing.s)
                    Text((thread.latestReply ?? thread.root).timestamp, format: .relative(presentation: .named))
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                Text(thread.root.shownText)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(2)
                Text("\(thread.replies) replies", bundle: .module)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.accent)
                    .padding(.top, HaloSpacing.xxs)
                if let latest = thread.latestReply {
                    Text(verbatim: "\(latest.name): \(latest.shownText)")
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(1)
                }
            }
            .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, HaloSpacing.l)
        .padding(.vertical, HaloSpacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

extension RoomThread.Message {
    var name: String { senderName ?? sender.rawValue }
    var shownText: String { text ?? String(localized: "Message", bundle: .module) }
}
