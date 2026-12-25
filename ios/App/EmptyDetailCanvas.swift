import HaloDesignSystem
import SwiftUI

/// Calm, branded empty state for the detail column on regular-width iPad / Mac before a chat is opened.
/// Keeps `"Select a chat"` as the headline to preserve the existing UI test contract.
struct EmptyDetailCanvas: View {
    let onQuickSwitcher: () -> Void
    let onNewChat: () -> Void
    let onSavedMessages: () -> Void
    let onServices: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: HaloSpacing.xl) {
                Spacer(minLength: HaloSpacing.xxl)

                VStack(spacing: HaloSpacing.m) {
                    ZStack {
                        RoundedRectangle(cornerRadius: HaloRadius.composer, style: .continuous)
                            .fill(HaloColor.accent.gradient)
                            .frame(width: 68, height: 68)
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(HaloTypography.title)
                            .foregroundStyle(HaloColor.onAccent)
                            .accessibilityHidden(true)
                    }
                    .shadow(color: HaloColor.accent.opacity(0.24), radius: 16, y: 6)

                    Text("Select a chat")
                        .font(HaloTypography.title)
                        .foregroundStyle(HaloColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)

                    Text("Pick a conversation from the sidebar or jump straight in.")
                        .font(HaloTypography.subheadline)
                        .foregroundStyle(HaloColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                }

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 200, maximum: 260), spacing: HaloSpacing.m)],
                    spacing: HaloSpacing.m
                ) {
                    actionCard(
                        title: String(localized: "Quick Switcher"),
                        subtitle: String(localized: "Jump to any chat or service"),
                        symbol: "magnifyingglass",
                        shortcut: "⌘K",
                        action: onQuickSwitcher
                    )
                    actionCard(
                        title: String(localized: "New chat"),
                        subtitle: String(localized: "Start a direct or group chat"),
                        symbol: "square.and.pencil",
                        shortcut: "⌘N",
                        action: onNewChat
                    )
                    actionCard(
                        title: String(localized: "Saved Messages"),
                        subtitle: String(localized: "Private encrypted notes"),
                        symbol: "bookmark.fill",
                        shortcut: nil,
                        action: onSavedMessages
                    )
                    actionCard(
                        title: String(localized: "Services"),
                        subtitle: String(localized: "Gallery, Daylog, Cards & Lists"),
                        symbol: "sparkles.rectangle.stack.fill",
                        shortcut: nil,
                        action: onServices
                    )
                }
                .frame(maxWidth: 540)

                HStack(spacing: HaloSpacing.l) {
                    shortcutHint("⌘F", label: String(localized: "Search"))
                    shortcutHint("⌘N", label: String(localized: "New chat"))
                    shortcutHint("⌃⌘S", label: String(localized: "Sidebar"))
                    shortcutHint("⌘,", label: String(localized: "Settings"))
                }
                .padding(.top, HaloSpacing.xs)

                Spacer(minLength: HaloSpacing.xxl)
            }
            .padding(.horizontal, HaloSpacing.xl)
            .frame(maxWidth: .infinity)
        }
        .background(HaloColor.bgPrimary)
    }

    private func actionCard(
        title: String,
        subtitle: String,
        symbol: String,
        shortcut: String?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: HaloSpacing.m) {
                Image(systemName: symbol)
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.accent)
                    .frame(width: 28, height: 28)
                    .background(HaloColor.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    HStack {
                        Text(title)
                            .font(HaloTypography.bodyEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: HaloSpacing.xs)
                        if let shortcut {
                            Text(verbatim: shortcut)
                                .font(HaloTypography.captionEmphasis)
                                .foregroundStyle(HaloColor.textSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous))
                        }
                    }
                    Text(subtitle)
                        .font(HaloTypography.caption)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(HaloSpacing.m)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.card, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HaloRadius.card, style: .continuous)
                    .strokeBorder(HaloColor.textSecondary.opacity(0.10), lineWidth: 0.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: HaloRadius.card, style: .continuous))
        }
        .buttonStyle(.haloPress)
        #if os(iOS)
        .hoverEffect(.lift)
        #endif
    }

    private func shortcutHint(_ keys: String, label: String) -> some View {
        HStack(spacing: HaloSpacing.xs) {
            Text(verbatim: keys)
                .font(HaloTypography.captionEmphasis)
                .foregroundStyle(HaloColor.textPrimary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous))
            Text(label)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
        }
    }
}
