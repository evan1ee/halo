#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

// MARK: - Room Hero Header

/// Chat info hero: avatar (with a camera badge for admins), title, topic, and one line with the encryption state and member
/// count.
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

            metadata
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, HaloSpacing.xs)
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
                .buttonStyle(.haloPress)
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

    private var metadata: some View {
        let encryption = isEncrypted ? String(localized: "Encrypted", bundle: .module) : String(localized: "Not encrypted", bundle: .module)
        return Label {
            Text(verbatim: "\(encryption) · \(memberCountText)")
        } icon: {
            Image(systemName: isEncrypted ? "lock.fill" : "lock.open").accessibilityHidden(true)
        }
        .labelStyle(TightLabelStyle())
        .font(HaloTypography.meta)
        .foregroundStyle(HaloColor.textSecondary)
        .multilineTextAlignment(.center)
        .accessibilityIdentifier("roomSecurityAndMembers")
    }
}

/// An icon that sits right beside its text: a label's own style reserves a column for it.
private struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: HaloSpacing.xs) {
            configuration.icon
            configuration.title
        }
    }
}

// MARK: - Photos card

/// The newest photos and videos of the chat, and the way to all its media.
struct RoomPhotosCard: View {
    let photos: [RoomMediaItem]
    let load: @MainActor (RoomMediaItem) async -> Data?

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            RoomDetailsRow(
                systemImage: "photo.on.rectangle.angled",
                tone: .blue,
                title: String(localized: "Photos, videos & files", bundle: .module)
            )
            if !photos.isEmpty {
                HStack(spacing: HaloSpacing.xs) {
                    ForEach(photos) { photo in
                        RoomMediaTile(item: photo) { await load(photo) }
                            .clipShape(.rect(cornerRadius: HaloRadius.small, style: .continuous))
                    }
                    // Fewer than four keep the size of four, at the leading edge.
                    ForEach(photos.count..<max(4, photos.count), id: \.self) { _ in
                        Color.clear.aspectRatio(1, contentMode: .fit)
                    }
                }
                .accessibilityHidden(true)  // the row is one button to the media page, where each has its own label
            }
        }
        .padding(.vertical, photos.isEmpty ? 0 : HaloSpacing.xs)
    }
}

// MARK: - Liquid Glass Quick-Action Strip

/// Floating Liquid Glass quick-action strip beneath the hero (`Search`, `Mute`, `Invite`, `Edit`), all the same height. The
/// notification choice itself has its own row below.
struct RoomDetailsQuickActionStrip: View {
    let isMuted: Bool
    let canInvite: Bool
    let canEditDetails: Bool
    let onSearch: (() -> Void)?
    let onToggleMute: () -> Void
    let onInvite: () -> Void
    let onEdit: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .headline) private var iconHeight = 22.0

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: HaloSpacing.s) {
                HStack(spacing: HaloSpacing.s) {
                    searchTile
                    muteTile
                }
                .fixedSize(horizontal: false, vertical: true)
                if canInvite || canEditDetails {
                    HStack(spacing: HaloSpacing.s) {
                        inviteTile
                        editTile
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        } else {
            HStack(spacing: HaloSpacing.s) {
                searchTile
                muteTile
                inviteTile
                editTile
            }
            .fixedSize(horizontal: false, vertical: true)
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
            .buttonStyle(.haloPressRow)
            .modifier(RoomQuickActionTileModifier(highlightTone: nil))
            .accessibilityLabel(String(localized: "Search in chat", bundle: .module))
            .accessibilityIdentifier("roomDetailsSearch")
        }
    }

    private var muteTile: some View {
        let title = isMuted ? String(localized: "Unmute", bundle: .module) : String(localized: "Mute", bundle: .module)
        return Button(action: onToggleMute) {
            quickActionLabel(systemImage: isMuted ? "bell.slash.fill" : "bell.fill", title: title)
        }
        .buttonStyle(.haloPressRow)
        .modifier(RoomQuickActionTileModifier(highlightTone: isMuted ? .rose : nil))
        .accessibilityLabel(title)
        .accessibilityIdentifier("roomQuickMute")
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
            .buttonStyle(.haloPressRow)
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
            .buttonStyle(.haloPressRow)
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
                .frame(height: iconHeight)  // the symbols differ in height; their titles must share one line
                .accessibilityHidden(true)
            Text(title)
                .font(HaloTypography.captionEmphasis)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, HaloSpacing.xs)
        .padding(.vertical, HaloSpacing.s)
        .frame(maxWidth: .infinity, minHeight: 74, maxHeight: .infinity)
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

/// Conditional soft-orange banner shown when the room has been upgraded (`m.room.tombstone`).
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
        let message = reason ?? String(localized: "This chat has been replaced by a newer version.", bundle: .module)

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
                Text("Upgraded chat", bundle: .module)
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
                Text("Go to new chat", bundle: .module)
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
