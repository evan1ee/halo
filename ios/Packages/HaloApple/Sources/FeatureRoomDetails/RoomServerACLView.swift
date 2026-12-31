import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Admin screen for editing `m.room.server_acl` rules with live lockout prevention.
struct RoomServerACLView: View {
    @State private var model: RoomServerACLModel
    @State private var newAllow = ""
    @State private var newDeny = ""
    @State private var confirmingSave = false
    @Environment(\.dismiss) private var dismiss

    init(model: RoomServerACLModel) { _model = State(initialValue: model) }

    var body: some View {
        Group {
            switch model.content {
            case .loading:
                LoadingState(.detail(rows: 4))
            case .failed(let message):
                ErrorState(title: String(localized: "Couldn't load server access rules", bundle: .module), message: message) {
                    Task { await model.load() }
                }
            case .loaded:
                form
            }
        }
        .navigationTitle(String(localized: "Server access", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Save", bundle: .module)) {
                    confirmingSave = true
                }
                .fontWeight(.semibold)
                .disabled(!model.canSave)
                .accessibilityIdentifier("saveServerACL")
            }
        }
        .task { await model.load() }
    }

    private var form: some View {
        HaloGroupedList {
            if !model.isConfigured {
                Section {
                    HaloBanner(
                        tone: .info,
                        icon: "info.circle.fill",
                        message: String(localized: "All servers are currently allowed by default.", bundle: .module)
                    )
                    .listRowInsets(EdgeInsets())
                }
            }

            if !model.validationIssues.isEmpty {
                Section {
                    ForEach(Array(model.validationIssues.enumerated()), id: \.offset) { _, issue in
                        HaloBanner(
                            tone: .danger,
                            icon: "exclamationmark.triangle.fill",
                            message: issueMessage(issue)
                        )
                        .listRowInsets(EdgeInsets())
                        .accessibilityIdentifier("serverACLValidationIssue")
                    }
                }
            }

            Section {
                ForEach(model.allow, id: \.self) { pattern in
                    HStack {
                        Text(verbatim: pattern).font(HaloTypography.body)
                        Spacer()
                        Button(role: .destructive) {
                            model.removeAllow(pattern)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(HaloColor.danger)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "Remove \(pattern)", bundle: .module))
                    }
                }
                HStack {
                    TextField(String(localized: "Server or pattern (e.g. * or *.example.org)", bundle: .module), text: $newAllow)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .accessibilityIdentifier("newAllowServerPattern")
                    Button(String(localized: "Add", bundle: .module)) {
                        if model.addAllow(newAllow) { newAllow = "" }
                    }
                    .disabled(RoomServerACLPolicy.normalizedPattern(newAllow) == nil)
                    .accessibilityIdentifier("addAllowServerPattern")
                }
            } header: {
                Text("Allowed servers", bundle: .module)
            } footer: {
                Text("Deny rules take precedence over allow rules. Supports * and ? wildcards.", bundle: .module)
            }

            Section(String(localized: "Blocked servers", bundle: .module)) {
                if model.deny.isEmpty {
                    Text("No blocked servers.", bundle: .module)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                ForEach(model.deny, id: \.self) { pattern in
                    HStack {
                        Text(verbatim: pattern).font(HaloTypography.body)
                        Spacer()
                        Button(role: .destructive) {
                            model.removeDeny(pattern)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(HaloColor.danger)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "Remove \(pattern)", bundle: .module))
                    }
                }
                HStack {
                    TextField(String(localized: "Server or pattern to block", bundle: .module), text: $newDeny)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .accessibilityIdentifier("newDenyServerPattern")
                    Button(String(localized: "Add", bundle: .module)) {
                        if model.addDeny(newDeny) { newDeny = "" }
                    }
                    .disabled(RoomServerACLPolicy.normalizedPattern(newDeny) == nil)
                    .accessibilityIdentifier("addDenyServerPattern")
                }
            }

            Section {
                Toggle(String(localized: "Allow IP address servers", bundle: .module), isOn: $model.allowIPLiterals)
                    .accessibilityIdentifier("allowIPLiteralsToggle")
            } footer: {
                Text("When turned off, servers identified directly by an IPv4 or IPv6 address cannot participate.", bundle: .module)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.load() }
        .haloTopFade(.grouped)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let error = model.error {
                HaloBanner(tone: .danger, icon: "exclamationmark.triangle.fill", message: error, onDismiss: { model.dismissError() })
                    .accessibilityIdentifier("serverACLError")
            }
        }
        .haloFeedback(.failure, trigger: model.error)
        .alert(String(localized: "Save server access rules?", bundle: .module), isPresented: $confirmingSave) {
            Button(String(localized: "Save rules", bundle: .module), role: .destructive) {
                Task { if await model.save() { dismiss() } }
            }
            .accessibilityIdentifier("confirmSaveServerACL")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Servers excluded by these rules will immediately lose access to this chat.", bundle: .module)
        }
    }

    private func issueMessage(_ issue: RoomServerACLPolicy.ValidationIssue) -> String {
        switch issue {
        case .emptyAllowList:
            String(localized: "Add at least one allowed server rule so this chat isn't permanently locked.", bundle: .module)
        case .locksOutOwnServer(let server):
            String(localized: "These rules would block your own server (\(server)) from this chat.", bundle: .module)
        case .invalidPattern(let pattern):
            String(localized: "Invalid server rule: \(pattern).", bundle: .module)
        }
    }
}
