#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The "New chat" sheet: the people you already write to first, a search for everyone else, and a page each for a new group
/// and for joining with an address. All logic lives in `NewChatViewModel`.
public struct NewChatView: View {
    enum Page: Hashable { case group, groupName, address, explorePublicRooms }

    @State private var model: NewChatViewModel
    @State private var path: [Page] = []
    @Environment(\.dismiss) private var dismiss

    public init(model: NewChatViewModel) { _model = State(initialValue: model) }

    public var body: some View {
        NavigationStack(path: $path) {
            List {
                Section { NewChatSearchField(model: model, identifier: "newChatSearch") }
                if model.isQueryEmpty {
                    Section {
                        pageRow(.group, title: String(localized: "New group", bundle: .module), detail: String(localized: "Pick people, then name it", bundle: .module), symbol: "person.2.fill", tone: .teal)
                            .accessibilityIdentifier("newGroup")
                        pageRow(.address, title: String(localized: "Join with an address", bundle: .module), detail: String(localized: "#name:server", bundle: .module), symbol: "number", tone: .indigo)
                            .accessibilityIdentifier("joinWithAddress")
                        if model.canExplorePublicRooms {
                            pageRow(
                                .explorePublicRooms,
                                title: String(localized: "Explore public rooms", bundle: .module),
                                detail: String(localized: "Browse rooms on your server", bundle: .module),
                                symbol: "globe",
                                tone: .blue
                            )
                            .accessibilityIdentifier("explorePublicRooms")
                        }
                    }
                }
                NewChatErrorSection(message: model.errorText)
                NewChatPeopleSection(model: model) { user in
                    Button { Task { await model.startChat(with: user) } } label: { NewChatPersonRow(user: user, model: model) }
                        .buttonStyle(.haloPressRow)
                        .accessibilityIdentifier("newChatPerson-\(user.id.rawValue)")
                }
            }
            .navigationTitle(String(localized: "New chat", bundle: .module))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { dismiss() }
                }
            }
            .onAppear { model.pageAppeared() }
        .haloFeedback(.reaction, trigger: model.invited.count)
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .group: NewGroupPeoplePage(model: model) { path.append(.groupName) }
                case .groupName: NewGroupNamePage(model: model)
                case .address: JoinAddressPage(model: model)
                case .explorePublicRooms:
                    if let exploreModel = model.makeExplorePublicRoomsModel() {
                        ExplorePublicRoomsView(model: exploreModel)
                    }
                }
            }
        }
        .task { await model.loadPeople() }
        .disabled(model.isWorking)
        .overlay {
            if model.isWorking {
                ZStack {
                    HaloColor.mediaBackdrop.opacity(0.18).ignoresSafeArea()
                    ProgressView()
                        .padding(HaloSpacing.l)
                        .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                        .haloContrastBorder(cornerRadius: HaloRadius.medium)
                }
            }
        }
        .interactiveDismissDisabled(model.isWorking)
    }

    private func pageRow(_ page: Page, title: String, detail: String, symbol: String, tone: FeatureIconTone) -> some View {
        NavigationLink(value: page) {
            HStack(spacing: HaloSpacing.m) {
                FeatureIconBadge(systemName: symbol, tone: tone, size: 40)
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    Text(title).font(HaloTypography.body).foregroundStyle(HaloColor.textPrimary)
                    Text(detail).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
                }
            }
        }
    }
}

// MARK: - New group

/// First step of a new group: who is in it.
private struct NewGroupPeoplePage: View {
    @Bindable var model: NewChatViewModel
    let onNext: () -> Void

    var body: some View {
        List {
            Section {
                NewChatSearchField(model: model, identifier: "newGroupSearch")
                if !model.invited.isEmpty { chips }
            }
            NewChatErrorSection(message: model.errorText)
            NewChatPeopleSection(model: model) { user in
                let picked = model.isPicked(user)
                Button { model.toggleInvite(user) } label: {
                    HStack {
                        NewChatPersonRow(user: user, model: model)
                        Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                            .font(HaloTypography.title)
                            .foregroundStyle(picked ? HaloColor.accent : HaloColor.textSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(.haloPressRow)
                .accessibilityAddTraits(picked ? .isSelected : [])
                .accessibilityIdentifier("newGroupPerson-\(user.id.rawValue)")
            }
        }
        .navigationTitle(String(localized: "New group", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Next", bundle: .module), action: onNext).accessibilityIdentifier("newGroupNext")
            }
        }
        .onAppear { model.pageAppeared() }
        .haloFeedback(.reaction, trigger: model.invited.count)
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: HaloSpacing.s) {
                ForEach(model.invited) { user in
                    Button { model.toggleInvite(user) } label: {
                        HStack(spacing: HaloSpacing.xs) {
                            Text(user.title).lineLimit(1)
                            Image(systemName: "xmark").font(HaloTypography.captionEmphasis)
                        }
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textPrimary)
                        .padding(.horizontal, HaloSpacing.m)
                        .frame(minHeight: 44)
                        .background(HaloColor.accent.opacity(0.16), in: .capsule)
                    }
                    .buttonStyle(.haloPress)
                    .accessibilityLabel(String(localized: "Remove \(user.title)", bundle: .module))
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// Second step: the name. The group exists only after Create.
private struct NewGroupNamePage: View {
    @Bindable var model: NewChatViewModel
    @FocusState private var nameFocused: Bool

    var body: some View {
        List {
            Section {
                TextField(String(localized: "Group name", bundle: .module), text: $model.roomName)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .onSubmit { create() }
                    .accessibilityIdentifier("newRoomName")
            }

            Section {
                Picker(
                    String(localized: "Visibility", bundle: .module),
                    selection: Binding(
                        get: { model.roomVisibility },
                        set: { model.selectRoomVisibility($0) }
                    )
                ) {
                    Text("Private", bundle: .module).tag(RoomCreationVisibility.privateRoom)
                    Text("Public", bundle: .module).tag(RoomCreationVisibility.publicRoom)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("newRoomVisibility")

                Toggle(String(localized: "Encrypt messages", bundle: .module), isOn: $model.roomIsEncrypted)
                    .accessibilityIdentifier("newRoomEncryption")
            } footer: {
                Text(visibilityFooter)
            }

            if model.roomVisibility == .publicRoom {
                Section {
                    TextField(String(localized: "local-alias (optional)", bundle: .module), text: $model.roomLocalAlias)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("newRoomAlias")
                } header: {
                    Text("Room address", bundle: .module)
                } footer: {
                    if !model.isLocalAliasValid {
                        Text("That can't be an address. Leave out spaces, # and :.", bundle: .module)
                            .foregroundStyle(HaloColor.danger)
                    } else if let preview = aliasPreview {
                        Text(preview)
                    } else {
                        Text("Give this public room an optional address on your server.", bundle: .module)
                    }
                }
            }
            NewChatErrorSection(message: model.errorText)
            if !model.invited.isEmpty {
                Section(String(localized: "Will be invited", bundle: .module)) {
                    ForEach(model.invited) { NewChatPersonRow(user: $0, model: model) }
                }
            }
        }
        .navigationTitle(String(localized: "Name the group", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Create", bundle: .module)) { create() }
                    .disabled(!model.canCreateRoom)
                    .accessibilityIdentifier("createRoom")
            }
        }
        .onAppear {
            model.pageAppeared()
            nameFocused = true
        }
    }

    private var visibilityFooter: String {
        switch (model.roomVisibility, model.roomIsEncrypted) {
        case (.privateRoom, true):
            String(localized: "Only people who are invited can join. Messages are encrypted, and encryption can't be turned off later.", bundle: .module)
        case (.privateRoom, false):
            String(localized: "Only people who are invited can join. Messages won't be encrypted; you can turn encryption on later.", bundle: .module)
        case (.publicRoom, true):
            String(localized: "Anyone can find and join this room. Messages are encrypted, and encryption can't be turned off later.", bundle: .module)
        case (.publicRoom, false):
            String(localized: "Anyone can find and join this room. Messages won't be encrypted; you can turn encryption on later.", bundle: .module)
        }
    }

    private var aliasPreview: String? {
        guard let server = model.ownServerName,
              let clean = try? RoomCreationOptions.validatedLocalAlias(model.roomLocalAlias)
        else { return nil }
        return "#\(clean):\(server)"
    }

    private func create() {
        guard model.canCreateRoom else { return }
        Task { await model.createRoom() }
    }
}

// MARK: - Join with an address

private struct JoinAddressPage: View {
    @Bindable var model: NewChatViewModel
    @FocusState private var focused: Bool

    var body: some View {
        List {
            Section {
                TextField(String(localized: "#name:server", bundle: .module), text: $model.roomAddress)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .focused($focused)
                    .submitLabel(.join)
                    .onSubmit { join() }
                    .accessibilityIdentifier("joinRoomAddress")
            } footer: {
                Text("Someone in the chat can give you its address. It starts with # or !.", bundle: .module)
            }
            NewChatErrorSection(message: model.errorText)
        }
        .navigationTitle(String(localized: "Join with an address", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Join", bundle: .module)) { join() }
                    .disabled(!model.canJoinRoom)
                    .accessibilityIdentifier("joinRoomButton")
            }
        }
        .onAppear {
            model.pageAppeared()
            focused = true
        }
    }

    private func join() {
        guard model.canJoinRoom else { return }
        Task { await model.joinRoom() }
    }
}

// MARK: - Shared parts

private struct NewChatSearchField: View {
    @Bindable var model: NewChatViewModel
    let identifier: String

    var body: some View {
        HStack(spacing: HaloSpacing.s) {
            Image(systemName: "magnifyingglass").foregroundStyle(HaloColor.textSecondary).accessibilityHidden(true)
            TextField(String(localized: "Name or @user:server", bundle: .module), text: $model.query)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier(identifier)
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(HaloColor.textSecondary)
                        .padding(HaloSpacing.m)
                        .contentShape(.rect)
                }
                .padding(-HaloSpacing.m)  // a full-size tap area without a taller row
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Clear search", bundle: .module))
            }
        }
    }
}

/// The people already chatted with, or what the search found.
private struct NewChatPeopleSection<Row: View>: View {
    let model: NewChatViewModel
    @ViewBuilder let row: (UserSummary) -> Row

    var body: some View {
        let listed = model.listed
        if !listed.isEmpty || !model.isQueryEmpty {
            Section {
                ForEach(listed) { row($0) }
                if model.isSearching && listed.isEmpty {
                    LoadingState(.rows(count: 3))
                } else if model.foundNobody {
                    Text("No one found. To reach someone the directory doesn't list, type their full ID, like @name:server.", bundle: .module)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .accessibilityIdentifier("newChatNoResults")
                }
            } header: {
                if model.isQueryEmpty { Text("People you chat with", bundle: .module) }
            }
        }
    }
}

private struct NewChatPersonRow: View {
    let user: UserSummary
    let model: NewChatViewModel

    var body: some View {
        HStack(spacing: HaloSpacing.m) {
            AvatarView(name: user.title, ref: user.avatar, size: 40, showsOuterFrame: false) { [model] in await model.avatarData($0) }
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(user.title).font(HaloTypography.body).foregroundStyle(HaloColor.textPrimary)
                if user.displayName?.isEmpty == false {
                    Text(user.id.rawValue).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}

private struct NewChatErrorSection: View {
    let message: String?

    var body: some View {
        if let message {
            Section {
                ErrorState(layout: .inline, title: String(localized: "That didn't work", bundle: .module), message: message)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
        }
    }
}
#endif
