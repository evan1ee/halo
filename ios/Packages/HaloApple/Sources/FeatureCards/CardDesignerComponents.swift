#if canImport(SwiftUI)
import HaloCardRendering
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Visual styling helpers for the Card Designer (semantic category tones and expiry preset labels).
enum CardDesignerStyle {
    static func tone(for category: CardModule.Category) -> FeatureIconTone {
        switch category {
        case .experience: .orange
        case .gift: .rose
        case .service: .teal
        case .time: .indigo
        case .privilege: .amber
        case .challenge: .green
        case .mystery: .violet
        case .friendship: .blue
        }
    }

    static func label(for preset: CardDesignerViewModel.ExpiryPreset) -> String {
        switch preset {
        case .oneWeek: String(localized: "1 week", bundle: .module)
        case .oneMonth: String(localized: "1 month", bundle: .module)
        case .threeMonths: String(localized: "3 months", bundle: .module)
        }
    }
}

// MARK: - Studio Preview Stage

/// Tactile preview stage that anchors `HaloCardFace` at the top of the Card Designer over a subtle radial glow
/// drawn from the selected artwork's palette.
struct CardDesignerPreviewStage: View {
    let preview: CardFaceModel
    let isPinned: Bool
    var onTap: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                if contrast != .increased {
                    RadialGradient(
                        colors: [
                            preview.artwork.ambientColor.opacity(dark ? 0.28 : 0.18),
                            preview.artwork.ambientColor.opacity(0),
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: 210
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }

                HaloCardFace(preview)
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.top, HaloSpacing.s)
                    .padding(.bottom, HaloSpacing.m)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: preview)

            if isPinned {
                Rectangle()
                    .fill(HaloColor.textSecondary.opacity(dark ? 0.20 : 0.12))
                    .frame(height: 0.5)
                    .accessibilityHidden(true)
            }
        }
        .background(HaloColor.bgSecondary)
    }
}

// MARK: - Miniature Template Tile

/// Miniature credit-card tile in the designer's template strip (`104 × 66 pt`).
struct CardTemplateTile: View {
    let template: CardTemplate
    let selected: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.legibilityWeight) private var legibilityWeight

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(spacing: HaloSpacing.xs) {
            ZStack(alignment: .topTrailing) {
                cardThumbnail
                    .frame(width: 104, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                            .strokeBorder(
                                template.isCustom
                                    ? HaloColor.textSecondary.opacity(dark ? 0.34 : 0.24)
                                    : HaloColor.mediaOverlayForeground.opacity(0.22),
                                style: template.isCustom
                                    ? StrokeStyle(lineWidth: 1.25, dash: [4, 3])
                                    : StrokeStyle(lineWidth: 0.75)
                            )
                    }
                    .padding(3)
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: HaloRadius.medium + 3, style: .continuous)
                                .strokeBorder(
                                    HaloColor.accent,
                                    lineWidth: HaloAccessibility.strokeWidth(
                                        base: 2.25,
                                        contrast: contrast,
                                        legibilityWeight: legibilityWeight
                                    )
                                )
                        }
                    }

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.accent)
                        .background(Circle().fill(HaloColor.bgElevated).padding(2))
                        .offset(x: 2, y: -2)
                        .accessibilityHidden(true)
                }
            }

            Text(template.localizedTitle)
                .font(selected ? HaloTypography.captionEmphasis : HaloTypography.caption)
                .foregroundStyle(selected ? HaloColor.textPrimary : HaloColor.textSecondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 108)
        }
        // The button carries the label and hint. Left as a child, the title is audited as a text node the size of the whole
        // tile, so its contrast is measured against the artwork and fails although the label colours pass.
        .accessibilityElement(children: .ignore)
    }

    @ViewBuilder
    private var cardThumbnail: some View {
        if template.isCustom {
            ZStack {
                HaloColor.bgElevated
                FeatureIconBadge(systemName: "square.and.pencil", tone: .violet, size: 30)
            }
        } else {
            ZStack {
                CardArtworkView(template.artwork)
                if !template.artwork.usesDarkText {
                    HaloColor.mediaBackdrop.opacity(0.22)
                }
                Text(template.emoji)
                    .font(.title2)
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Artwork Swatch

/// Circular artwork swatch (`44 × 44 pt` inside a `50 × 50 pt` hit target) with floating selection ring and checkmark.
struct CardArtworkSwatch: View {
    let artwork: CardArtwork
    let selected: Bool

    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.legibilityWeight) private var legibilityWeight

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    var body: some View {
        ZStack {
            CardArtworkView(artwork)
                .frame(width: 42, height: 42)
                .clipShape(Circle())
                .overlay {
                    if !selected {
                        Circle()
                            .strokeBorder(HaloColor.textSecondary.opacity(0.28), lineWidth: 1)
                    }
                }

            if selected {
                Image(systemName: "checkmark")
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(artwork.foregroundInk)
                    .shadow(color: HaloColor.mediaBackdrop.opacity(artwork.usesDarkText ? 0 : 0.35), radius: 2, y: 1)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: 50, height: 50)
        .overlay {
            if selected {
                Circle()
                    .strokeBorder(
                        HaloColor.accent,
                        lineWidth: HaloAccessibility.strokeWidth(
                            base: 2.5,
                            contrast: contrast,
                            legibilityWeight: legibilityWeight
                        )
                    )
            }
        }
        .contentShape(Circle())
    }
}

// MARK: - Grouped Section & Banners

/// Rounded grouped container matching Halo's Settings and Room Info surface language.
struct CardDesignerSectionCard<Content: View>: View {
    let title: String
    var trailingLabel: String?
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.uppercased())
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: HaloSpacing.s)
                if let trailingLabel {
                    Text(trailingLabel)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                }
            }
            .padding(.horizontal, HaloSpacing.xs)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .background(HaloColor.bgElevated, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
                    .strokeBorder(
                        HaloColor.textSecondary.opacity(contrast == .increased ? 0.42 : (dark ? 0.18 : 0.08)),
                        lineWidth: contrast == .increased ? 1 : 0.5
                    )
                    .allowsHitTesting(false)
            }
        }
    }
}

struct CardDesignerInsetDivider: View {
    var leadingInset: CGFloat = HaloSpacing.m

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(HaloColor.textSecondary.opacity(colorScheme == .dark ? 0.22 : 0.14))
            .frame(height: 0.5)
            .padding(.leading, leadingInset)
            .accessibilityHidden(true)
    }
}

/// Soft semantic callout card for unencrypted-room notices or send errors.
struct CardDesignerNoticeBanner: View {
    let systemImage: String
    let tone: FeatureIconTone
    let message: String
    var isError: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        HStack(alignment: .center, spacing: HaloSpacing.m) {
            FeatureIconBadge(systemName: systemImage, tone: tone, size: 28)
            Text(message)
                .font(HaloTypography.meta)
                .foregroundStyle(isError ? HaloColor.danger : HaloColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, HaloSpacing.m)
        .padding(.vertical, HaloSpacing.s + 2)
        .background(
            tone.backgroundColor(dark: dark),
            in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
                .strokeBorder(
                    tone.foregroundColor(dark: dark, highContrast: contrast == .increased)
                        .opacity(contrast == .increased ? 0.55 : 0.20),
                    lineWidth: contrast == .increased ? 1 : 0.75
                )
                .allowsHitTesting(false)
        }
    }
}
#endif
