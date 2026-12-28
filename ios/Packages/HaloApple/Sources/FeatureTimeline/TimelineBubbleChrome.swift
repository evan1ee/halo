#if canImport(SwiftUI)
import HaloDesignSystem
import SwiftUI

private func resolvedBackdropKind(_ kind: RoomBackdropKind, hasBackdrop: Bool) -> RoomBackdropKind {
    kind != .none ? kind : (hasBackdrop ? .photo : .none)
}

/// Sender name rendered inside a message bubble or card in the sender's WCAG AA deterministic tint.
struct BubbleEmbeddedSenderLabel: View {
    let name: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        SenderNameLabel(name: name, ink: AnyShapeStyle(AvatarTint.senderColor(for: name, dark: colorScheme == .dark)))
            .font(HaloTypography.senderName)
            .timelineMetadata()
    }
}

/// A sender's name with their status emoji after it. A long name truncates; the emoji never does.
struct SenderNameLabel: View {
    let name: String
    let ink: AnyShapeStyle
    @Environment(\.senderStatusEmoji) private var status

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.xs) {
            Text(name).foregroundStyle(ink).lineLimit(1)
            // An emoji fills its whole box where letters fill part of it: a smaller size looks level with the name.
            if let status { Text(status).font(HaloTypography.caption).fixedSize() }
        }
        .accessibilityElement(children: .combine)
    }
}

extension EnvironmentValues {
    /// Set by each row, so every place that draws its sender's name shows the same status.
    @Entry var senderStatusEmoji: String?
}

/// Compact frosted pill overlaid at the top-leading corner of edge-to-edge media (photos, videos, GIFs, maps).
/// Never intercepts taps on the underlying media.
struct MediaCornerSenderPill: View {
    let name: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let opaque = reduceTransparency || contrast == .increased
        let dark = colorScheme == .dark
        let fillOpacity = opaque ? 1.0 : (dark ? 0.78 : 0.82)
        let strokeColor = HaloColor.textSecondary.opacity(contrast == .increased ? 0.35 : 0.16)

        SenderNameLabel(name: name, ink: AnyShapeStyle(AvatarTint.senderColor(for: name, dark: dark)))
            .font(HaloTypography.senderName)
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, 2.5)
            .background {
                if opaque {
                    Capsule().fill(HaloColor.bgPrimary)
                } else {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay { Capsule().fill(HaloColor.bgPrimary.opacity(fillOpacity)) }
                }
            }
            .overlay {
                Capsule().strokeBorder(strokeColor, lineWidth: 0.5)
            }
            .allowsHitTesting(false)
            .timelineMetadata()
    }
}

/// Smoked translucent glass pill overlaid at the bottom-trailing corner of edge-to-edge visual media,
/// matching the smoked date divider. Preserves hit-testing so read-receipt avatars remain tappable.
struct MediaCornerFooterPill<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let opaque = reduceTransparency || contrast == .increased
        let strokeColor = HaloColor.mediaOverlayForeground.opacity(contrast == .increased ? 0.40 : 0.18)

        content
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background {
                if opaque {
                    Capsule().fill(HaloColor.mediaBackdrop)
                } else {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay {
                            Capsule().fill(HaloColor.mediaBackdrop.opacity(RoomBackdropChip.smokedPillOpacity))
                        }
                }
            }
            .overlay {
                Capsule().strokeBorder(strokeColor, lineWidth: 0.5)
            }
    }
}

/// Lightweight sender label for floating/non-bubble rows (Stickers, Card steps).
/// Uses a frosted pill over busy wallpapers and bare tinted text on plain or scenic backgrounds.
struct WhisperSenderPill: View {
    let name: String
    @Environment(\.roomBackdropKind) private var kind
    @Environment(\.hasRoomBackdrop) private var hasBackdrop

    var body: some View {
        let effective = resolvedBackdropKind(kind, hasBackdrop: hasBackdrop)
        if effective == .photo || effective == .graphic {
            MediaCornerSenderPill(name: name)
        } else {
            BubbleEmbeddedSenderLabel(name: name)
        }
    }
}

/// External footer wrapper for Stickers, Halo Cards, Card steps, and Link Previews.
/// Renders a smoked glass pill over busy wallpapers and bare secondary text on plain or scenic backgrounds.
struct MediaSmokedFooterChip<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content
    @Environment(\.roomBackdropKind) private var kind
    @Environment(\.hasRoomBackdrop) private var hasBackdrop

    var body: some View {
        let effective = resolvedBackdropKind(kind, hasBackdrop: hasBackdrop)
        let usesSmoked = effective == .photo || effective == .graphic
        if usesSmoked {
            MediaCornerFooterPill {
                content(true)
            }
        } else {
            content(false)
        }
    }
}

/// Subtle hairline border and light-mode elevation for edge-to-edge rounded media surfaces.
private struct MediaHairlineBorderModifier: ViewModifier {
    let corners: HaloBubbleCorners
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast
    @Environment(\.legibilityWeight) private var legibilityWeight

    func body(content: Content) -> some View {
        let contrast = HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
        let highContrast = contrast == .increased
        let dark = colorScheme == .dark
        let strokeColor = highContrast
            ? HaloColor.textSecondary.opacity(0.45)
            : (dark ? HaloColor.mediaOverlayForeground.opacity(0.11) : HaloColor.textPrimary.opacity(0.08))
        let strokeWidth = highContrast
            ? HaloAccessibility.strokeWidth(base: 1, contrast: contrast, legibilityWeight: legibilityWeight)
            : 0.5

        content
            .shadow(
                color: (!dark && corners.hasRoundedCorners) ? HaloColor.mediaBackdrop.opacity(0.08) : .clear,
                radius: 3.5,
                x: 0,
                y: 1.5
            )
            .overlay {
                if corners.hasRoundedCorners {
                    corners.shape
                        .strokeBorder(strokeColor, lineWidth: strokeWidth)
                        .allowsHitTesting(false)
                }
            }
    }
}

extension View {
    /// Applies a subtle hairline rim matching grouped continuous corners around edge-to-edge media.
    func haloMediaHairline(corners: HaloBubbleCorners) -> some View {
        modifier(MediaHairlineBorderModifier(corners: corners))
    }
}
#endif
