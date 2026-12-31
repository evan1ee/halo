import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The chat's addresses: add, remove, and choose the main one.
struct RoomAddressesView: View {
    @State private var model: RoomAddressesModel
    @State private var name = ""
    @State private var removing: RoomAddresses.Entry?

    init(model: RoomAddressesModel) { _model = State(initialValue: model) }

    var body: some View {
        Group {
            switch model.content {
            case .loading: LoadingState(.detail(rows: 3))
            case .failed(let text):
                ErrorState(title: String(localized: "Couldn't load the addresses", bundle: .module), message: text) { Task { await model.load() } }
            case .loaded(let addresses): list(addresses)
            }
        }
        .navigationTitle(String(localized: "Addresses", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .task { await model.load() }
    }

    private func list(_ addresses: RoomAddresses) -> some View {
        HaloGroupedList {
            Section {
                if addresses.entries.isEmpty {
                    Text("This chat has no address yet.", bundle: .module).font(HaloTypography.body).foregroundStyle(HaloColor.textSecondary)
                }
                ForEach(addresses.entries) { row($0) }
            } footer: {
                Text("An address is a name people can use to find this chat. Who can join is a separate setting.", bundle: .module)
            }
            Section(String(localized: "New address", bundle: .module)) {
                HStack(spacing: HaloSpacing.xxs) {
                    Text(verbatim: "#").foregroundStyle(HaloColor.textSecondary).accessibilityHidden(true)
                    TextField(String(localized: "name", bundle: .module), text: $name)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .submitLabel(.done)
                        .onSubmit(add)
                        .accessibilityLabel(String(localized: "Name of the new address", bundle: .module))
                        .accessibilityIdentifier("newAddress")
                    Text(verbatim: ":\(model.server)").foregroundStyle(HaloColor.textSecondary).lineLimit(1).truncationMode(.middle)
                }
                .font(HaloTypography.body)
                Button(action: add) {
                    HStack {
                        Text("Add address", bundle: .module)
                        if model.change == .adding {
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                    }
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || model.change != nil)
                .accessibilityIdentifier("addAddress")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.load() }
        .haloTopFade(.grouped)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = model.error {
                HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissError() })
                    .accessibilityIdentifier("addressError")
            }
        }
        .haloFeedback(.failure, trigger: model.error)
        .alert(
            String(localized: "Remove this address?", bundle: .module),
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing
        ) { entry in
            Button(String(localized: "Remove", bundle: .module), role: .destructive) { Task { await model.remove(entry.alias) } }
                .accessibilityIdentifier("confirmRemoveAddress")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: { entry in
            if entry.alias.serverName == model.server {
                Text("\(entry.alias.rawValue) no longer leads to this chat, and someone else can take it.", bundle: .module)
            } else {
                Text("The chat no longer shows \(entry.alias.rawValue). It is on another server, so it can keep leading here.", bundle: .module)
            }
        }
    }

    private func add() {
        let typed = name
        Task { if await model.add(typed) { name = "" } }
    }

    private func row(_ entry: RoomAddresses.Entry) -> some View {
        HStack(spacing: HaloSpacing.s) {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(verbatim: entry.alias.rawValue).font(HaloTypography.body).foregroundStyle(HaloColor.textPrimary)
                if entry.isMain {
                    Text("Main address", bundle: .module).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.accent)
                } else if !entry.isAnnounced {
                    Text("Works, but isn't shown in the chat", bundle: .module).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: HaloSpacing.xs)
            if model.change == .changing(entry.alias) {
                ProgressView().controlSize(.small).accessibilityLabel(String(localized: "Saving", bundle: .module))
            } else {
                Menu {
                    if !entry.isMain {
                        Button { Task { await model.makeMain(entry.alias) } } label: {
                            Label(String(localized: "Make main address", bundle: .module), systemImage: "star")
                        }
                    }
                    Button { UIPasteboard.general.string = entry.alias.rawValue } label: {
                        Label(String(localized: "Copy", bundle: .module), systemImage: "doc.on.doc")
                    }
                    Button(role: .destructive) { removing = entry } label: {
                        Label(String(localized: "Remove address", bundle: .module), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(model.change != nil)
                .accessibilityLabel(String(localized: "Options for \(entry.alias.rawValue)", bundle: .module))
                .accessibilityIdentifier("address-\(entry.alias.rawValue)")
            }
        }
    }
}
