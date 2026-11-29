#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The "New chat" sheet. All logic lives in `NewChatViewModel`.
public struct NewChatView: View {
    @State private var model: NewChatViewModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool

    public init(model: NewChatViewModel) { _model = State(initialValue: model) }

    public var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "Find a person", bundle: .module)) {
                    HStack(spacing: 8) {
                        TextField(String(localized: "Name or @user:server", bundle: .module), text: $model.query)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                            .focused($searchFocused)
                            .accessibilityIdentifier("newChatSearch")
                        if !model.query.isEmpty {
                            Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                .buttonStyle(.plain)
                                .accessibilityLabel(String(localized: "Clear search", bundle: .module))
                        }
                    }
                    if model.isSearching && model.candidates.isEmpty {
                        LoadingState(.rows(count: 3))
                    } else if model.foundNobody {
                        Text("No one found. To reach someone the directory doesn't list, type their full ID, like @name:server.", bundle: .module)
                            .font(.footnote).foregroundStyle(.secondary)
                            .accessibilityIdentifier("newChatNoResults")
                    }
                    ForEach(model.candidates) { user in
                        HStack {
                            Button { Task { await model.startChat(with: user) } } label: {
                                HStack(spacing: 10) {
                                    AvatarCircle(name: user.title, imageData: nil, size: 32)
                                    VStack(alignment: .leading) {
                                        Text(user.title)
                                        if user.displayName != nil { Text(user.id.rawValue).font(.caption).foregroundStyle(.secondary) }
                                    }
                                }
                            }
                            .foregroundStyle(.primary)
                            Spacer()
                            Button(model.invited.contains { $0.id == user.id } ? String(localized: "Added", bundle: .module) : String(localized: "Add to room", bundle: .module)) { model.toggleInvite(user) }
                                .font(.caption).buttonStyle(.bordered)
                        }
                    }
                }
                Section {
                    TextField(String(localized: "Room name", bundle: .module), text: $model.roomName).accessibilityIdentifier("newRoomName")
                        .submitLabel(.done).onSubmit { if model.canCreateRoom { Task { await model.createRoom() } } }
                    if !model.invited.isEmpty { Text(String(localized: "Inviting ", bundle: .module) + model.invited.map(\.title).joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary) }
                    Button { Task { await model.createRoom() } } label: {
                        // A list row drops the disabled look of a Label: grey it out explicitly until there's a name.
                        Label(String(localized: "Create room", bundle: .module), systemImage: "plus.circle.fill")
                            .foregroundStyle(model.canCreateRoom ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    }.disabled(!model.canCreateRoom).accessibilityIdentifier("createRoom")
                } header: {
                    Text("Or create a private room", bundle: .module)
                } footer: {
                    Text("Name the room, then create it. To invite people, find them above and tap \"Add to room\". Messages are encrypted.", bundle: .module)
                }
                Section {
                    TextField(String(localized: "#room:server or !id:server", bundle: .module), text: $model.roomAddress)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                        .submitLabel(.join)
                        .onSubmit { if model.canJoinRoom { Task { await model.joinRoom() } } }
                        .accessibilityIdentifier("joinRoomAddress")
                    Button { Task { await model.joinRoom() } } label: {
                        Label(String(localized: "Join room", bundle: .module), systemImage: "arrow.right.circle.fill")
                            .foregroundStyle(model.canJoinRoom ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    }
                    .disabled(!model.canJoinRoom)
                    .accessibilityIdentifier("joinRoomButton")
                } header: {
                    Text("Or join a room by address", bundle: .module)
                } footer: {
                    Text("Enter a Matrix room alias (#room:server) or room ID (!id:server) to join directly.", bundle: .module)
                }
                if let error = model.errorText {
                    Section {
                        ErrorState(layout: .inline, title: String(localized: "Couldn't complete action", bundle: .module), message: error)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }
            }
            .navigationTitle(String(localized: "New chat", bundle: .module))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel", bundle: .module)) { dismiss() }.disabled(model.isWorking) } }
            .overlay { if model.isWorking { ProgressView() } }
            .onAppear { searchFocused = true }  // the sheet is opened to type a name: the keyboard is up at once
        }
        .interactiveDismissDisabled(model.isWorking)
    }
}
#endif
