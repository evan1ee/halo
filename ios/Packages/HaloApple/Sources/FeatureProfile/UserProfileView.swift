import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The profile sheet of a person. All logic lives in `UserProfileViewModel`.
public struct UserProfileView: View {
    @State private var model: UserProfileViewModel
    @State private var avatar: Data?
    @State private var copied = false
    @Environment(\.dismiss) private var dismiss

    public init(model: UserProfileViewModel) { _model = State(initialValue: model) }

    public var body: some View {
        NavigationStack {
            Group {
                switch model.content {
                case .loading:
                    LoadingState(.detail(rows: 3))
                case .failed(let text):
                    ErrorState(
                        icon: "person.crop.circle.badge.exclamationmark",
                        title: String(localized: "Couldn't load the profile", bundle: .module),
                        message: text
                    ) {
                        Task { await model.load() }
                    }
                case .loaded(let profile, let ignored): list(profile, ignored: ignored)
                }
            }
            .navigationTitle(String(localized: "Profile", bundle: .module))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done", bundle: .module)) { dismiss() } } }
        }
        .task { await model.load() }
        .task { avatar = await model.avatarData() }
    }

    private func list(_ profile: UserProfile, ignored: Bool) -> some View {
        let nonEmptyName = profile.displayName.flatMap { $0.isEmpty ? nil : $0 }
        let name = nonEmptyName ?? String(localized: "No display name", bundle: .module)
        let initialSeed = nonEmptyName ?? profile.userID.rawValue
        return List {
            Section {
                VStack(spacing: 8) {
                    AvatarCircle(name: initialSeed, imageData: avatar, size: 80)
                    // The user ID always shows under the name: a display name alone can impersonate (USER_PROFILES §10).
                    Text(name).font(.title3.bold()).multilineTextAlignment(.center)
                    Text(profile.userID.rawValue).font(.subheadline).foregroundStyle(.secondary).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                Button {
                    copy(profile.userID.rawValue)
                    copied = true
                } label: {
                    Label(copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy user ID", bundle: .module), systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                if let url = model.shareURL {
                    ShareLink(item: url) {
                        Label(String(localized: "Share profile link", bundle: .module), systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("shareUserLink")
                }
            }
            if !model.isMe {
                Section {
                    Button { Task { await model.message() } } label: {
                        Label(String(localized: "Message", bundle: .module), systemImage: "bubble.left")
                    }
                    .accessibilityIdentifier("messageUser")
                    Button(role: ignored ? nil : .destructive) { Task { await model.toggleIgnore() } } label: {
                        Label(ignored ? String(localized: "Unignore", bundle: .module) : String(localized: "Ignore", bundle: .module), systemImage: ignored ? "hand.raised.slash" : "hand.raised")
                    }
                    .accessibilityIdentifier("ignoreUser")
                } footer: {
                    Text(ignored ? String(localized: "You don't see this person's messages.", bundle: .module) : String(localized: "Ignoring hides this person's messages and invitations everywhere.", bundle: .module))
                }
            }
            if let error = model.actionError {
                Section {
                    ErrorState(layout: .inline, title: String(localized: "That didn't work", bundle: .module), message: error)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
            }
        }
        .disabled(model.isWorking)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }

    private func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }
}
