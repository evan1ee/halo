import HaloApplication
import HaloDesignSystem
import SwiftUI

public extension PreferencesStore {
    /// The chosen message colours; Halo's own for a pair this build doesn't have.
    var messageColors: HaloBubbleTheme { HaloBubbleTheme(rawValue: bubbleTheme) ?? .halo }
}

/// Settings → Appearance & Effects → Message colors: the built-in sent and received pairs. A tap applies to every chat at once.
struct MessageColorsSettingsView: View {
    let preferences: PreferencesStore
    @Environment(\.dynamicTypeSize) private var typeSize

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 140 : 96), spacing: HaloSpacing.m)]
    }

    var body: some View {
        let current = preferences.messageColors
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.l) {
                ChatLookPreview().environment(\.haloBubbleTheme, current)
                LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                    ForEach(HaloBubbleTheme.allCases) { theme in
                        Button { preferences.bubbleTheme = theme.rawValue } label: {
                            LookTile(title: theme.title, isSelected: theme == current, height: 96) {
                                PairPicture().environment(\.haloBubbleTheme, theme)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(theme == current ? .isSelected : [])
                        .accessibilityIdentifier("message-colors-\(theme.rawValue)")
                    }
                }
                Text("Colors for the messages you receive and send, in every chat. Only you see them.", bundle: .module)
                    .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
            .padding(HaloSpacing.l)
        }
        .background(HaloColor.bgSecondary)
        .settingsSubpageChrome(title: String(localized: "Message colors", bundle: .module))
        .haloFeedback(.reaction, trigger: current)
    }
}

/// A received and a sent bubble, without words.
private struct PairPicture: View {
    var body: some View {
        VStack(spacing: HaloSpacing.s) {
            bubble(isOwn: false)
            bubble(isOwn: true)
        }
        .padding(HaloSpacing.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(HaloColor.bgPrimary)
    }

    private func bubble(isOwn: Bool) -> some View {
        Capsule().fill(HaloBubbleFill(isOwn: isOwn))
            .frame(height: 28)
            .padding(isOwn ? .leading : .trailing, HaloSpacing.xl)
    }
}
