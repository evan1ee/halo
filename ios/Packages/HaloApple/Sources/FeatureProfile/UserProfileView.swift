import HaloApplication
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The profile sheet of a person. All logic lives in `UserProfileViewModel`.
public struct UserProfileView: View {
    @State private var model: UserProfileViewModel
    @State private var avatar: Data?
    @State private var copyFeedback = HaloCopyFeedback()
    @State private var confirmingBlock = false
    @State private var reporting: ReportModel?
    @State private var reportingName = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
                case .loaded(let profile, let ignored):
                    list(profile, ignored: ignored)
                }
            }
                .haloLoadingFade(model.content == .loading)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done", bundle: .module)) { dismiss() }
                }
            }
        }
        .task { await model.load() }
        .task { avatar = await model.avatarData() }
    }

    private func list(_ profile: UserProfile, ignored: Bool) -> some View {
        let nonEmptyName = profile.displayName.flatMap { $0.isEmpty ? nil : $0 }
        let name = nonEmptyName ?? String(localized: "No display name", bundle: .module)
        let initialSeed = nonEmptyName ?? profile.userID.rawValue
        let homeserver = homeserverDomain(from: profile.userID.rawValue)

        return HaloGroupedList {
            Section {
                UserProfileHeroHeader(
                    name: name,
                    userID: profile.userID.rawValue,
                    initialSeed: initialSeed,
                    avatarData: avatar,
                    copied: copyFeedback.isCopied
                ) {
                    copyFeedback.copy(profile.userID.rawValue, announcement: String(localized: "User ID copied", bundle: .module))
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: HaloSpacing.l, bottom: 0, trailing: HaloSpacing.l))
                .listRowSeparator(.hidden)

                UserProfileQuickActionStrip(
                    showsMessage: !model.isMe,
                    isWorking: model.isWorking,
                    shareURL: model.shareURL,
                    onMessage: { Task { await model.message() } }
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: HaloSpacing.xs, leading: HaloSpacing.l, bottom: HaloSpacing.xs, trailing: HaloSpacing.l))
                .listRowSeparator(.hidden)
            }

            if let homeserver {
                Section {
                    LabeledContent(String(localized: "Server", bundle: .module), value: homeserver)
                }
            }

            if !model.isMe {
                Section {
                    Button(role: ignored ? nil : .destructive) {
                        if ignored {
                            Task { await model.toggleIgnore() }
                        } else {
                            confirmingBlock = true
                        }
                    } label: {
                        HStack(spacing: HaloSpacing.m) {
                            FeatureIconBadge(
                                systemName: ignored ? "hand.raised.slash.fill" : "hand.raised.fill",
                                tone: .rose,
                                size: 28
                            )
                            Text(ignored ? String(localized: "Unblock", bundle: .module) : String(localized: "Block", bundle: .module))
                                .font(HaloTypography.body)
                                .foregroundStyle(ignored ? HaloColor.textPrimary : HaloColor.danger)
                            Spacer()
                            if model.isWorking {
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .accessibilityIdentifier("ignoreUser")
                    if model.canReport {
                        Button(role: .destructive) {
                            reportingName = name
                            reporting = model.makeReportModel(displayName: name)
                        } label: {
                            HStack(spacing: HaloSpacing.m) {
                                FeatureIconBadge(
                                    systemName: "flag.fill",
                                    tone: .amber,
                                    size: 28
                                )
                                Text("Report…", bundle: .module)
                                    .font(HaloTypography.body)
                                    .foregroundStyle(HaloColor.danger)
                                Spacer()
                            }
                        }
                        .accessibilityIdentifier("reportUser")
                        .accessibilityLabel(String(localized: "Report user", bundle: .module))
                    }
                } footer: {
                    if model.canReport {
                        Text(
                            ignored
                                ? String(localized: "You don't see this person's messages. Reporting sends this chat to your server admins.", bundle: .module)
                                : String(localized: "Blocking hides messages everywhere. Reporting sends this chat to your server admins and can also block \(name).", bundle: .module)
                        )
                    } else {
                        Text(
                            ignored
                                ? String(localized: "You don't see this person's messages.", bundle: .module)
                                : String(localized: "Blocking hides this person's messages and invitations everywhere.", bundle: .module)
                        )
                    }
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
        .haloTopFade(.grouped)
        .haloFeedback(.success, trigger: copyFeedback.triggerCount)
        .disabled(model.isWorking)
        .alert(String(localized: "Block \(name)?", bundle: .module), isPresented: $confirmingBlock) {
            Button(String(localized: "Block", bundle: .module), role: .destructive) { Task { await model.toggleIgnore() } }
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Their messages and invitations will be hidden everywhere until you unblock them.", bundle: .module)
        }
        .sheet(item: $reporting, onDismiss: { Task { await model.load() } }) { report in
            UserProfileReportSheet(model: report, userName: reportingName)
        }
    }

    private func homeserverDomain(from userID: String) -> String? {
        guard let colon = userID.firstIndex(of: ":") else { return nil }
        let domain = userID[userID.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
        return domain.isEmpty ? nil : domain
    }
}

/// Floating profile hero: `88 pt` `AvatarCircle`, bold display name, and selectable tap-to-copy Matrix ID capsule
/// (the user ID always appears beneath the display name to prevent impersonation).
struct UserProfileHeroHeader: View {
    let name: String
    let userID: String
    let initialSeed: String
    let avatarData: Data?
    let copied: Bool
    let onCopyID: () -> Void

    var body: some View {
        VStack(spacing: HaloSpacing.s) {
            AvatarCircle(name: initialSeed, imageData: avatarData, size: 88)

            Text(name)
                .font(HaloTypography.title)
                .foregroundStyle(HaloColor.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, HaloSpacing.xxs)

            Button(action: onCopyID) {
                HStack(spacing: HaloSpacing.xs) {
                    Text(userID)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .textSelection(.enabled)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(copied ? HaloColor.success : HaloColor.textSecondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, HaloSpacing.m)
                .padding(.vertical, HaloSpacing.xs)
                .frame(minHeight: 44)
                .background(HaloColor.bgSecondary, in: Capsule())
            }
            .buttonStyle(.haloPress)
            .accessibilityLabel(copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy user ID", bundle: .module))
            .accessibilityIdentifier("copyUserID")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, HaloSpacing.xs)
        .padding(.bottom, HaloSpacing.s)
    }
}

/// Floating Liquid Glass quick-action strip beneath `UserProfileHeroHeader` (`Message`, `Share`).
struct UserProfileQuickActionStrip: View {
    let showsMessage: Bool
    let isWorking: Bool
    let shareURL: URL?
    let onMessage: () -> Void

    var body: some View {
        if showsMessage || shareURL != nil {
            HStack(spacing: HaloSpacing.s) {
                if showsMessage {
                    HaloQuickActionTile(
                        systemImage: "bubble.left.fill",
                        title: String(localized: "Message", bundle: .module),
                        isBusy: isWorking,
                        action: onMessage
                    )
                    .accessibilityIdentifier("messageUser")
                }
                if let shareURL {
                    let shape = RoundedRectangle(cornerRadius: HaloRadius.card, style: .continuous)
                    ShareLink(item: shareURL) {
                        VStack(spacing: HaloSpacing.xs) {
                            Image(systemName: "square.and.arrow.up")
                                .font(HaloTypography.headline)
                                .frame(height: 20)
                                .accessibilityHidden(true)
                            Text("Share", bundle: .module)
                                .font(HaloTypography.captionEmphasis)
                                .lineLimit(1)
                        }
                        .foregroundStyle(HaloColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .padding(.horizontal, HaloSpacing.xs)
                        .padding(.vertical, HaloSpacing.s)
                        .background(HaloColor.bgElevated.opacity(0.82), in: shape)
                        .haloGlass(.regular.interactive(), in: shape)
                        .contentShape(shape)
                    }
                    .buttonStyle(.haloPressRow)
                    .accessibilityLabel(String(localized: "Share profile link", bundle: .module))
                    .accessibilityIdentifier("shareUserLink")
                }
            }
        }
    }
}

/// Reports the chat where a user's profile was opened, offering an optional "Also block" toggle.
private struct UserProfileReportSheet: View {
    @Bindable var model: ReportModel
    let userName: String
    @Environment(\.dismiss) private var dismiss

    private var reason: Binding<HaloReportReason?> {
        Binding(
            get: { model.reason.map(Self.shown) },
            set: { model.reason = $0.map(Self.stored) }
        )
    }

    private var phase: HaloReportForm.Phase {
        switch model.phase {
        case .editing: .editing
        case .sending: .sending
        case .sent(let error): .sent(followUpError: error)
        }
    }

    var body: some View {
        HaloReportForm(
            kind: .roomUser(name: userName),
            homeserverHost: model.context.homeserverHost,
            supportAddress: model.context.supportAddress,
            phase: phase,
            canSubmit: model.canSubmit,
            errorMessage: model.error,
            reason: reason,
            otherText: $model.otherText,
            alsoFollowUp: $model.alsoFollowUp,
            onSubmit: { Task { await model.submit() } },
            onClose: { dismiss() }
        )
        .presentationDetents([.medium, .large])
    }

    private static func shown(_ reason: ReportModel.Reason) -> HaloReportReason {
        switch reason {
        case .spam: .spam
        case .harassment: .harassment
        case .inappropriate: .inappropriate
        case .other: .other
        }
    }

    private static func stored(_ reason: HaloReportReason) -> ReportModel.Reason {
        switch reason {
        case .spam: .spam
        case .harassment: .harassment
        case .inappropriate: .inappropriate
        case .other: .other
        }
    }
}
