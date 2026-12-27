#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

struct ExplorePublicRoomsView: View {
    @State private var model: ExplorePublicRoomsViewModel

    init(model: ExplorePublicRoomsViewModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: HaloSpacing.s) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityHidden(true)
                    TextField(String(localized: "Search public rooms", bundle: .module), text: $model.searchTerm)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { Task { await model.load() } }
                        .accessibilityIdentifier("exploreSearchField")
                }

                HStack(spacing: HaloSpacing.s) {
                    Image(systemName: "server.rack")
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityHidden(true)
                    TextField(
                        model.ownServerName.map { String(localized: "Server (default: \($0))", bundle: .module) }
                            ?? String(localized: "Server (optional)", bundle: .module),
                        text: $model.serverText
                    )
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { Task { await model.load() } }
                    .accessibilityIdentifier("exploreServerField")
                }

                Button {
                    Task { await model.load() }
                } label: {
                    HStack {
                        Text(String(localized: "Search", bundle: .module))
                        Spacer()
                        if model.isLoading {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(model.isLoading)
                .accessibilityIdentifier("exploreSearchButton")
            }

            if let error = model.errorText, !model.rooms.isEmpty {
                Section {
                    ErrorState(layout: .inline, title: String(localized: "Couldn't load public rooms", bundle: .module), message: error) {
                        Task { await model.load() }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }

            if !model.hasLoaded && model.isLoading {
                Section {
                    LoadingState(.rows(count: 4))
                }
            } else if model.rooms.isEmpty, let error = model.errorText {
                Section {
                    ErrorState(title: String(localized: "Couldn't load public rooms", bundle: .module), message: error) {
                        Task { await model.load() }
                    }
                }
            } else if model.hasLoaded && model.rooms.isEmpty {
                Section {
                    EmptyState(
                        icon: "globe",
                        title: String(localized: "No public rooms found", bundle: .module),
                        message: String(localized: "Try another search term or server name.", bundle: .module)
                    )
                }
            } else {
                Section {
                    ForEach(model.rooms) { room in
                        Button {
                            model.select(room)
                        } label: {
                            PublicRoomRow(room: room, model: model)
                        }
                        .buttonStyle(.haloPressRow)
                        .accessibilityIdentifier("publicRoom-\(room.id.rawValue)")
                    }
                    if model.nextBatch != nil {
                        Button {
                            Task { await model.loadMore() }
                        } label: {
                            HStack {
                                Text(model.isLoadingMore
                                     ? String(localized: "Loading more…", bundle: .module)
                                     : String(localized: "Load more", bundle: .module))
                                if model.isLoadingMore {
                                    Spacer()
                                    ProgressView().controlSize(.small)
                                }
                            }
                        }
                        .disabled(model.isLoading || model.isLoadingMore)
                        .accessibilityIdentifier("exploreLoadMore")
                    }
                }
            }
        }
        .navigationTitle(String(localized: "Explore public rooms", bundle: .module))
        .refreshable { await model.load() }
        .task {
            guard !model.hasLoaded else { return }
            await model.load()
        }
    }
}

private struct PublicRoomRow: View {
    let room: PublicRoomSummary
    let model: ExplorePublicRoomsViewModel

    var body: some View {
        HStack(alignment: .top, spacing: HaloSpacing.m) {
            AvatarView(name: room.title, ref: room.avatar, size: 44, showsOuterFrame: false) { [model] in
                await model.avatarData($0)
            }
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                HStack(alignment: .center, spacing: HaloSpacing.xs) {
                    Text(room.title)
                        .font(HaloTypography.bodyEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if room.joinRule == .askToJoin {
                        HaloStatusPill(String(localized: "Ask to join", bundle: .module), tone: .indigo)
                    }
                }
                if let alias = room.canonicalAlias, !alias.isEmpty, alias != room.title {
                    Text(alias)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(1)
                }
                if let topic = room.topic, !topic.isEmpty {
                    Text(topic)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(2)
                }
                Text(String(localized: "\(room.memberCount) members", bundle: .module))
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloColor.textSecondary)
            }
        }
        .padding(.vertical, HaloSpacing.xxs)
        .contentShape(.rect)
    }
}
#endif
