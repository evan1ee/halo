import SwiftUI

/// Two sample messages in the chosen colours on the chosen background, so a look can be judged before going back to a chat.
public struct ChatLookPreview: View {
    /// How much of `BgPrimary` backs the controls drawn over the backdrop; `ColorContrastTests` checks text on it.
    public static let controlFillOpacity = 0.76

    private let backdrop: RoomBackdrop?
    private let scopeLabel: String?
    private let showsRichSample: Bool
    private let showsPattern: Binding<Bool>?
    private let onExpand: (() -> Void)?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.haloPaper) private var paper
    @Environment(\.haloBubbleTheme) private var theme

    public init(
        backdrop: RoomBackdrop? = nil,
        scopeLabel: String? = nil,
        showsRichSample: Bool = false,
        showsPattern: Binding<Bool>? = nil,
        onExpand: (() -> Void)? = nil
    ) {
        self.backdrop = backdrop
        self.scopeLabel = scopeLabel
        self.showsRichSample = showsRichSample
        self.showsPattern = showsPattern
        self.onExpand = onExpand
    }

    private var isSceneActive: Bool {
        if case .scene = backdrop { return true }
        return false
    }

    public var body: some View {
        VStack(spacing: HaloSpacing.s) {
            if showsRichSample, scopeLabel != nil || showsPattern != nil || onExpand != nil {
                topControls
            }
            Spacer(minLength: 0)
            Text("Today", bundle: .module)
                .font(HaloTypography.captionEmphasis)
                .haloBackdropPill()
                .padding(.bottom, HaloSpacing.xxs)

            if showsRichSample {
                bubble(
                    String(localized: "How does this look?", bundle: .module),
                    isOwn: false,
                    sender: "Sam",  // l10n:exempt: sample contact name in preview
                    time: "9:24"  // l10n:exempt: sample timestamp in preview
                )
                bubble(
                    String(localized: "Just right.", bundle: .module),
                    isOwn: true,
                    sender: nil,
                    time: "9:26"  // l10n:exempt: sample timestamp in preview
                )
            } else {
                bubble(String(localized: "How does this look?", bundle: .module), isOwn: false)
                bubble(String(localized: "Just right.", bundle: .module), isOwn: true)
            }
        }
        .padding(showsRichSample ? HaloSpacing.m : HaloSpacing.l)
        .frame(maxWidth: .infinity, minHeight: showsRichSample ? 210 : 200)
        .haloRoomBackdropEnvironment(backdrop)
        .background {
            if let backdrop { RoomBackdropView(backdrop) } else { HaloColor.bgPrimary }
        }
        .clipShape(.rect(cornerRadius: HaloRadius.bubble, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
                .strokeBorder(HaloColor.textSecondary.opacity(0.16), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: showsRichSample ? .contain : .ignore)
        .accessibilityHidden(!showsRichSample)
    }

    private var topControls: some View {
        HStack(spacing: HaloSpacing.xs) {
            if let scopeLabel {
                Text(scopeLabel)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xxs + 1)
                    .background(HaloColor.bgPrimary.opacity(Self.controlFillOpacity), in: .capsule)
                    .overlay(Capsule().strokeBorder(HaloColor.textSecondary.opacity(0.18), lineWidth: 0.5))
                    .accessibilityHidden(true)
                    .accessibilityIdentifier("bg-scope-label")
            }
            Spacer(minLength: HaloSpacing.xs)
            if isSceneActive, let showsPattern {
                Button {
                    showsPattern.wrappedValue.toggle()
                } label: {
                    Label(
                        showsPattern.wrappedValue
                            ? String(localized: "Pattern", bundle: .module)
                            : String(localized: "Plain", bundle: .module),
                        systemImage: showsPattern.wrappedValue ? "sparkles" : "circle"
                    )
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xxs + 1)
                    .background(HaloColor.bgPrimary.opacity(Self.controlFillOpacity), in: .capsule)
                    .overlay(Capsule().strokeBorder(HaloColor.textSecondary.opacity(0.18), lineWidth: 0.5))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.capsule)
                }
                .buttonStyle(.haloPress)
                .accessibilityIdentifier("bg-pattern-toggle")
            }
            if let onExpand {
                Button(action: onExpand) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(HaloTypography.captionEmphasis)
                        .foregroundStyle(HaloColor.textPrimary)
                        .padding(HaloSpacing.xs + 2)
                        .background(HaloColor.bgPrimary.opacity(Self.controlFillOpacity), in: .circle)
                        .overlay(Circle().strokeBorder(HaloColor.textSecondary.opacity(0.18), lineWidth: 0.5))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.haloPress)
                .accessibilityLabel(String(localized: "Full-screen preview", bundle: .module))
                .accessibilityIdentifier("bg-fullscreen")
            }
        }
    }

    private func bubble(_ message: String, isOwn: Bool, sender: String? = nil, time: String? = nil) -> some View {
        let corners = HaloBubbleCorners.grouped(isOwn: isOwn, continuesRun: false, endsRun: true)
        let style = HaloTextBubbleStyle.style(isOwn: isOwn, paper: paper, theme: theme, hasBackdrop: backdrop != nil)
        let fill: AnyShapeStyle = switch style {
        case .filled: AnyShapeStyle(HaloBubbleFill(isOwn: isOwn))
        case .solid: AnyShapeStyle(HaloColor.paperOwn)
        case .bare: AnyShapeStyle(.clear)
        }
        return VStack(alignment: .leading, spacing: 2) {
            if let sender {
                Text(verbatim: sender)
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(AvatarTint.senderColor(for: sender, dark: colorScheme == .dark))
            }
            if let time {
                HStack(alignment: .lastTextBaseline, spacing: HaloSpacing.s) {
                    Text(message)
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textPrimary)
                    Text(verbatim: time)
                        .font(HaloTypography.caption)
                        .monospacedDigit()
                        .foregroundStyle(HaloBubbleSecondaryInk())
                }
            } else {
                Text(message)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
            }
        }
        .haloTextBubbleInks(style)
        .padding(.horizontal, HaloSpacing.m)
        .padding(.top, sender != nil ? 7 : HaloSpacing.s)
        .padding(.bottom, time != nil ? 7 : HaloSpacing.s)
        .background(fill, in: corners.shape)
        .haloBackdropBase(corners: corners)
        .frame(maxWidth: .infinity, alignment: isOwn ? .trailing : .leading)
        .accessibilityHidden(true)
    }
}

/// A picture above its name in a grid of looks, ringed and checked when it is the chosen one.
public struct LookTile<Picture: View>: View {
    private let title: String
    private let isSelected: Bool
    private let height: CGFloat
    private let picture: Picture

    public init(title: String, isSelected: Bool, height: CGFloat = 128, @ViewBuilder picture: () -> Picture) {
        self.title = title
        self.isSelected = isSelected
        self.height = height
        self.picture = picture()
    }

    public var body: some View {
        VStack(spacing: HaloSpacing.xs) {
            picture
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .clipShape(.rect(cornerRadius: HaloRadius.medium, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                        .strokeBorder(isSelected ? HaloColor.accent : HaloColor.textSecondary.opacity(0.25), lineWidth: isSelected ? 3 : 1)
                }
                .overlay(alignment: .bottomTrailing) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(HaloTypography.headline)
                            .foregroundStyle(HaloColor.onAccent, HaloColor.accent)
                            .padding(HaloSpacing.s)
                    }
                }
            Text(title).font(HaloTypography.meta).foregroundStyle(HaloColor.textPrimary)
        }
        .contentShape(.rect)
    }
}
