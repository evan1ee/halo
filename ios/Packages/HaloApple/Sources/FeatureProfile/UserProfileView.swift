import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The profile sheet of a person (USER_PROFILES). All logic lives in `UserProfileViewModel`.
public struct UserProfileView: View {
    @State private var model: UserProfileViewModel
    @State private var avatar: Data?
    @State private var copied = false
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

        return List {
            // Floating Hero & Liquid Glass Quick-Action Strip (matches Room Info Proposal A)
            Section {
                UserProfileHeroHeader(
                    name: name,
                    userID: profile.userID.rawValue,
                    initialSeed: initialSeed,
                    avatarData: avatar,
                    copied: copied
                ) {
                    copy(profile.userID.rawValue)
                    copied = true
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: HaloSpacing.l, bottom: 0, trailing: HaloSpacing.l))
                .listRowSeparator(.hidden)

                UserProfileQuickActionStrip(
                    showsMessage: !model.isMe,
                    copied: copied,
                    shareURL: model.shareURL,
                    onMessage: { Task { await model.message() } },
                    onCopy: {
                        copy(profile.userID.rawValue)
                        copied = true
                    }
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: HaloSpacing.xs, leading: HaloSpacing.l, bottom: HaloSpacing.xs, trailing: HaloSpacing.l))
                .listRowSeparator(.hidden)
            }

            if let homeserver {
                Section {
                    LabeledContent(String(localized: "Homeserver", bundle: .module), value: homeserver)
                }
            }

            if !model.isMe {
                Section {
                    Button(role: ignored ? nil : .destructive) {
                        Task { await model.toggleIgnore() }
                    } label: {
                        HStack(spacing: HaloSpacing.m) {
                            FeatureIconBadge(
                                systemName: ignored ? "hand.raised.slash.fill" : "hand.raised.fill",
                                tone: .rose,
                                size: 28
                            )
                            Text(ignored ? String(localized: "Unignore", bundle: .module) : String(localized: "Ignore", bundle: .module))
                                .font(HaloTypography.body)
                                .foregroundStyle(ignored ? HaloColor.textPrimary : HaloColor.danger)
                        }
                    }
                    .accessibilityIdentifier("ignoreUser")
                } footer: {
                    Text(
                        ignored
                            ? String(localized: "You don't see this person's messages.", bundle: .module)
                            : String(localized: "Ignoring hides this person's messages and invitations everywhere.", bundle: .module)
                    )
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
        .scrollEdgeEffectHidden(true, for: .top)
        .disabled(model.isWorking)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }

    private func homeserverDomain(from userID: String) -> String? {
        guard let colon = userID.firstIndex(of: ":") else { return nil }
        let domain = userID[userID.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
        return domain.isEmpty ? nil : domain
    }

    private func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }
}

/// Floating profile hero: `88 pt` `AvatarCircle`, bold display name, and selectable tap-to-copy Matrix ID capsule
/// (the user ID always appears beneath the display name to prevent impersonation, `USER_PROFILES §10`).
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
                .background(HaloColor.bgSecondary, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy user ID", bundle: .module))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, HaloSpacing.xs)
        .padding(.bottom, HaloSpacing.s)
    }
}

/// Floating Liquid Glass quick-action strip beneath `UserProfileHeroHeader` (`Message`, `Copy ID`, `Share`).
struct UserProfileQuickActionStrip: View {
    let showsMessage: Bool
    let copied: Bool
    let shareURL: URL?
    let onMessage: () -> Void
    let onCopy: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: HaloSpacing.s) {
                messageTile
                HStack(spacing: HaloSpacing.s) {
                    copyTile
                    shareTile
                }
            }
        } else {
            HStack(spacing: HaloSpacing.s) {
                messageTile
                copyTile
                shareTile
            }
        }
    }

    @ViewBuilder
    private var messageTile: some View {
        if showsMessage {
            Button(action: onMessage) {
                tileLabel(systemImage: "bubble.left.fill", title: String(localized: "Message", bundle: .module))
            }
            .buttonStyle(.plain)
            .modifier(UserProfileQuickTileModifier())
            .accessibilityIdentifier("messageUser")
        }
    }

    private var copyTile: some View {
        Button(action: onCopy) {
            tileLabel(
                systemImage: copied ? "checkmark" : "doc.on.doc",
                title: copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy ID", bundle: .module)
            )
        }
        .buttonStyle(.plain)
        .modifier(UserProfileQuickTileModifier())
        .accessibilityLabel(copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy user ID", bundle: .module))
        .accessibilityIdentifier("copyUserID")
    }

    @ViewBuilder
    private var shareTile: some View {
        if let shareURL {
            ShareLink(item: shareURL) {
                tileLabel(systemImage: "square.and.arrow.up", title: String(localized: "Share", bundle: .module))
            }
            .buttonStyle(.plain)
            .modifier(UserProfileQuickTileModifier())
            .accessibilityLabel(String(localized: "Share profile link", bundle: .module))
            .accessibilityIdentifier("shareUserLink")
        }
    }

    private func tileLabel(systemImage: String, title: String) -> some View {
        VStack(spacing: HaloSpacing.xs) {
            Image(systemName: systemImage)
                .font(HaloTypography.headline)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Text(title)
                .font(HaloTypography.captionEmphasis)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .padding(.horizontal, HaloSpacing.xs)
        .padding(.vertical, HaloSpacing.s)
    }
}

private struct UserProfileQuickTileModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.haloReduceTransparencyOverride) private var overrideReduceTransparency
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    func body(content: Content) -> some View {
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let opaque = HaloAccessibility.reduceTransparency(
            environment: reduceTransparency,
            override: overrideReduceTransparency
        ) || highContrast
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let fill: Color = opaque ? HaloColor.bgElevated : HaloColor.bgElevated.opacity(dark ? 0.72 : 0.88)
        let borderColor = HaloColor.textPrimary.opacity(highContrast ? 0.35 : (dark ? 0.12 : 0.08))

        content
            .foregroundStyle(HaloColor.textPrimary)
            .background(fill, in: shape)
            .modifier(UserProfileGlassModifier(enabled: !opaque, shape: shape))
            .overlay(shape.strokeBorder(borderColor, lineWidth: highContrast ? 1.25 : 0.75))
            .shadow(color: HaloColor.mediaBackdrop.opacity(dark ? 0.25 : 0.06), radius: 8, y: 3)
            .contentShape(shape)
    }
}

private struct UserProfileGlassModifier: ViewModifier {
    let enabled: Bool
    let shape: RoundedRectangle

    func body(content: Content) -> some View {
        if enabled {
            content.haloGlass(.regular.interactive(), in: shape)
        } else {
            content
        }
    }
}
