#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

// MARK: - Room Hero Header

/// Floating Room Info hero: `88 pt` avatar (with optional camera badge for admins), bold room title, topic,
/// and soft semantic metadata pills (`Encrypted` / `Not encrypted` + member count).
struct RoomDetailsHeroHeader<AvatarContent: View>: View {
    let title: String
    let topic: String?
    let isEncrypted: Bool
    let memberCountText: String
    let canEditDetails: Bool
    let hasAvatar: Bool
    @Binding var showingPhotoPicker: Bool
    let onRemovePhoto: () -> Void
    @ViewBuilder let avatarContent: () -> AvatarContent

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    var body: some View {
        VStack(spacing: HaloSpacing.s) {
            avatarControl

            Text(title)
                .font(HaloTypography.title)
                .foregroundStyle(HaloColor.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, HaloSpacing.xxs)

            if let topic, !topic.isEmpty {
                Text(topic)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, HaloSpacing.s)
            }

            metadataPills
                .padding(.top, HaloSpacing.xxs)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, HaloSpacing.xs)
        .padding(.bottom, HaloSpacing.s)
    }

    @ViewBuilder
    private var avatarControl: some View {
        if canEditDetails {
            if hasAvatar {
                Menu {
                    Button {
                        showingPhotoPicker = true
                    } label: {
                        Label(String(localized: "Change photo", bundle: .module), systemImage: "photo")
                    }
                    .accessibilityIdentifier("changeRoomPhoto")

                    Button(role: .destructive, action: onRemovePhoto) {
                        Label(String(localized: "Remove photo", bundle: .module), systemImage: "trash")
                    }
                    .accessibilityIdentifier("removeRoomPhoto")
                } label: {
                    avatarWithCameraBadge
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Change photo", bundle: .module))
                .accessibilityIdentifier("changeRoomPhoto")
            } else {
                Button {
                    showingPhotoPicker = true
                } label: {
                    avatarWithCameraBadge
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Choose photo", bundle: .module))
                .accessibilityIdentifier("changeRoomPhoto")
            }
        } else {
            avatarContent()
        }
    }

    private var avatarWithCameraBadge: some View {
        let dark = colorScheme == .dark
        return ZStack(alignment: .bottomTrailing) {
            avatarContent()
            Image(systemName: "camera.fill")
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textPrimary)
                .frame(width: 28, height: 28)
                .background(HaloColor.bgElevated, in: Circle())
                .overlay(
                    Circle()
                        .strokeBorder(HaloColor.bgPrimary, lineWidth: 2)
                )
                .shadow(color: HaloColor.mediaBackdrop.opacity(dark ? 0.35 : 0.14), radius: 4, y: 2)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var metadataPills: some View {
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let encTone: FeatureIconTone = isEncrypted ? .teal : .orange
        let encBg = encTone.backgroundColor(dark: dark)
        let encFg = encTone.foregroundColor(dark: dark, highContrast: highContrast)

        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: HaloSpacing.xs))
            : AnyLayout(HStackLayout(spacing: HaloSpacing.xs))

        layout {
            HStack(spacing: HaloSpacing.xs) {
                Image(systemName: isEncrypted ? "lock.fill" : "lock.open")
                    .font(HaloTypography.captionEmphasis)
                    .accessibilityHidden(true)
                Text(isEncrypted ? String(localized: "Encrypted", bundle: .module) : String(localized: "Not encrypted", bundle: .module))
                    .font(HaloTypography.captionEmphasis)
            }
            .foregroundStyle(encFg)
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.xs)
            .background(encBg, in: Capsule())

            HStack(spacing: HaloSpacing.xs) {
                Image(systemName: "person.2.fill")
                    .font(HaloTypography.captionEmphasis)
                    .accessibilityHidden(true)
                Text(memberCountText)
                    .font(HaloTypography.captionEmphasis)
            }
            .foregroundStyle(HaloColor.textSecondary)
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.xs)
            .background(HaloColor.bgSecondary, in: Capsule())
        }
    }
}

// MARK: - Liquid Glass Quick-Action Strip

/// Floating Liquid Glass quick-action strip beneath the Room Hero (`Search`, `Notifications`, `Invite`, `Edit`).
struct RoomDetailsQuickActionStrip: View {
    let notificationMode: RoomNotificationChoice
    let canInvite: Bool
    let canEditDetails: Bool
    let onSearch: (() -> Void)?
    let onSelectNotificationMode: (RoomNotificationChoice) -> Void
    let onInvite: () -> Void
    let onEdit: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isMuted: Bool { notificationMode == .mute }

    private var notificationLabel: String {
        switch notificationMode {
        case .allMessages: String(localized: "All", bundle: .module)
        case .mentionsAndKeywords: String(localized: "Mentions", bundle: .module)
        case .mute: String(localized: "Muted", bundle: .module)
        }
    }

    private var notificationSymbol: String {
        switch notificationMode {
        case .allMessages: "bell.fill"
        case .mentionsAndKeywords: "bell.badge.fill"
        case .mute: "bell.slash.fill"
        }
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: HaloSpacing.s) {
                HStack(spacing: HaloSpacing.s) {
                    searchTile
                    notificationsTile
                }
                if canInvite || canEditDetails {
                    HStack(spacing: HaloSpacing.s) {
                        inviteTile
                        editTile
                    }
                }
            }
        } else {
            HStack(spacing: HaloSpacing.s) {
                searchTile
                notificationsTile
                inviteTile
                editTile
            }
        }
    }

    @ViewBuilder
    private var searchTile: some View {
        if let onSearch {
            Button(action: onSearch) {
                quickActionLabel(
                    systemImage: "magnifyingglass",
                    title: String(localized: "Search", bundle: .module)
                )
            }
            .buttonStyle(.plain)
            .modifier(RoomQuickActionTileModifier(highlightTone: nil))
            .accessibilityLabel(String(localized: "Search in chat", bundle: .module))
            .accessibilityIdentifier("roomDetailsSearch")
        }
    }

    private var notificationsTile: some View {
        Menu {
            notificationMenuOption(.allMessages, title: String(localized: "All messages", bundle: .module), symbol: "bell.fill")
            notificationMenuOption(.mentionsAndKeywords, title: String(localized: "Mentions and keywords", bundle: .module), symbol: "bell.badge.fill")
            notificationMenuOption(.mute, title: String(localized: "Mute", bundle: .module), symbol: "bell.slash.fill")
        } label: {
            quickActionLabel(
                systemImage: notificationSymbol,
                title: notificationLabel
            )
        }
        .buttonStyle(.plain)
        .modifier(RoomQuickActionTileModifier(highlightTone: isMuted ? .rose : nil))
        .accessibilityLabel(String(localized: "Notifications", bundle: .module))
        .accessibilityValue(notificationLabel)
        .accessibilityIdentifier("roomQuickNotifications")
    }

    @ViewBuilder
    private var inviteTile: some View {
        if canInvite {
            Button(action: onInvite) {
                quickActionLabel(
                    systemImage: "person.badge.plus",
                    title: String(localized: "Invite", bundle: .module)
                )
            }
            .buttonStyle(.plain)
            .modifier(RoomQuickActionTileModifier(highlightTone: nil))
            .accessibilityLabel(String(localized: "Invite someone", bundle: .module))
            .accessibilityIdentifier("inviteToRoom")
        }
    }

    @ViewBuilder
    private var editTile: some View {
        if canEditDetails {
            Button(action: onEdit) {
                quickActionLabel(
                    systemImage: "pencil",
                    title: String(localized: "Edit", bundle: .module)
                )
            }
            .buttonStyle(.plain)
            .modifier(RoomQuickActionTileModifier(highlightTone: nil))
            .accessibilityLabel(String(localized: "Edit name and topic", bundle: .module))
            .accessibilityIdentifier("editRoom")
        }
    }

    private func quickActionLabel(systemImage: String, title: String) -> some View {
        VStack(spacing: HaloSpacing.xs) {
            Image(systemName: systemImage)
                .font(HaloTypography.headline)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Text(title)
                .font(HaloTypography.captionEmphasis)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .padding(.horizontal, HaloSpacing.xs)
        .padding(.vertical, HaloSpacing.s)
    }

    private func notificationMenuOption(_ choice: RoomNotificationChoice, title: String, symbol: String) -> some View {
        Button {
            onSelectNotificationMode(choice)
        } label: {
            if notificationMode == choice {
                Label(title, systemImage: "checkmark")
            } else {
                Label(title, systemImage: symbol)
            }
        }
    }
}

/// Visual surface of one Liquid Glass tile inside `RoomDetailsQuickActionStrip`.
/// Applied outside `Button`/`Menu` so glass/environment modifiers never cross `Menu`'s label attribute namespace.
private struct RoomQuickActionTileModifier: ViewModifier {
    let highlightTone: FeatureIconTone?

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

        let foreground: Color = if let highlightTone {
            highlightTone.foregroundColor(dark: dark, highContrast: highContrast)
        } else {
            HaloColor.textPrimary
        }

        let fill: Color = if let highlightTone {
            highlightTone.backgroundColor(dark: dark)
        } else if opaque {
            HaloColor.bgElevated
        } else {
            HaloColor.bgElevated.opacity(dark ? 0.72 : 0.88)
        }

        let borderColor: Color = if let highlightTone {
            highlightTone.foregroundColor(dark: dark, highContrast: highContrast).opacity(highContrast ? 0.45 : 0.16)
        } else {
            HaloColor.textPrimary.opacity(highContrast ? 0.35 : (dark ? 0.12 : 0.08))
        }

        content
            .foregroundStyle(foreground)
            .background(fill, in: shape)
            .modifier(QuickActionGlassModifier(enabled: !opaque && highlightTone == nil, shape: shape))
            .overlay(shape.strokeBorder(borderColor, lineWidth: highContrast ? 1.25 : 0.75))
            .shadow(
                color: HaloColor.mediaBackdrop.opacity(dark ? 0.25 : 0.06),
                radius: 8,
                y: 3
            )
            .contentShape(shape)
    }
}

private struct QuickActionGlassModifier: ViewModifier {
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

// MARK: - Upgraded Room Callout Banner

/// Conditional soft-orange banner shown when the room has been upgraded (`m.room.tombstone`, ROOM_MANAGEMENT FR-11).
struct RoomUpgradedBanner: View {
    let reason: String?
    let onOpenSuccessor: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    var body: some View {
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let bannerTone: FeatureIconTone = .orange
        let tintBackground = bannerTone.backgroundColor(dark: dark)
        let tintForeground = bannerTone.foregroundColor(dark: dark, highContrast: highContrast)
        let message = reason ?? String(localized: "This room has been replaced by a newer version.", bundle: .module)

        Group {
            if let onOpenSuccessor {
                Button(action: onOpenSuccessor) {
                    bannerContent(message: message, tintForeground: tintForeground, dark: dark, highContrast: highContrast, showsOpenPill: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("roomDetailsOpenSuccessor")
            } else {
                bannerContent(message: message, tintForeground: tintForeground, dark: dark, highContrast: highContrast, showsOpenPill: false)
            }
        }
        .listRowBackground(tintBackground.opacity(dark ? 0.72 : 0.85))
    }

    private func bannerContent(
        message: String,
        tintForeground: Color,
        dark: Bool,
        highContrast: Bool,
        showsOpenPill: Bool
    ) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.s))
            : AnyLayout(HStackLayout(alignment: .center, spacing: HaloSpacing.m))

        return layout {
            FeatureIconBadge(systemName: "arrow.up.circle.fill", tone: .orange, size: 34)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text("Upgraded room", bundle: .module)
                    .font(HaloTypography.bodyEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(message)
                    .font(HaloTypography.caption)
                    .foregroundStyle(tintForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if showsOpenPill {
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: HaloSpacing.xs)
                }
                Text("Go to new room", bundle: .module)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xs)
                    .background(HaloColor.bgElevated.opacity(dark ? 0.80 : 0.92), in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(tintForeground.opacity(highContrast ? 0.45 : 0.18), lineWidth: 1)
                    )
            }
        }
        .padding(.vertical, HaloSpacing.xs)
    }
}

// MARK: - Semantic Hub Row & Member Role Badge

/// Standard Room Info row matching `SettingsHubRow`: `28×28` `FeatureIconBadge` + title + optional trailing value.
struct RoomDetailsRow: View {
    let systemImage: String
    let tone: FeatureIconTone
    let title: String
    var value: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                FeatureIconBadge(systemName: systemImage, tone: tone, size: 28)
                Text(title)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let value, !value.isEmpty {
                    Text(value)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, HaloSpacing.xxs)
        } else {
            HStack(spacing: HaloSpacing.m) {
                FeatureIconBadge(systemName: systemImage, tone: tone, size: 28)
                Text(title)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
                    .lineLimit(2)
                Spacer(minLength: HaloSpacing.s)
                if let value, !value.isEmpty {
                    Text(value)
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

/// Semantic tinted role pill (`Creator`, `Admin`, `Moderator`) meeting WCAG AA/AAA contrast in Light and Dark modes.
struct RoomMemberRoleBadge: View {
    let label: String
    let powerLevel: RoomPowerLevel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var tone: FeatureIconTone {
        switch powerLevel {
        case .infinite: .violet
        case .level(let value) where value >= 100: .blue
        case .level(let value) where value >= 50: .teal
        default: .indigo
        }
    }

    var body: some View {
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let bg = tone.backgroundColor(dark: dark)
        let fg = tone.foregroundColor(dark: dark, highContrast: highContrast)

        Text(label)
            .font(HaloTypography.captionEmphasis)
            .foregroundStyle(fg)
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.xxs)
            .background(bg, in: Capsule())
    }
}
#endif
