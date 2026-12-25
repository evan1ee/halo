import FeatureRoomList
import HaloDesignSystem
import HaloFoundation
import SwiftUI

/// Floating keyboard-first jump palette (`⌘K`) for rooms, Services, Saved Messages, and Settings.
struct QuickSwitcherView: View {
    struct Item: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let symbol: String
        let badge: String
        let action: @MainActor () -> Void
    }

    let items: [Item]
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selectedIndex = 0
    @State private var hoveredID: String?
    @FocusState private var searchFocused: Bool

    private var filtered: [Item] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.subtitle.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: HaloSpacing.s) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(HaloColor.textSecondary)
                    .accessibilityHidden(true)
                TextField("Jump to a chat, service, or setting…", text: $query)
                    .textFieldStyle(.plain)
                    .font(HaloTypography.body)
                    .focused($searchFocused)
                    .submitLabel(.go)
                    .onSubmit { openSelected() }
                    .onKeyPress(.downArrow) {
                        moveSelection(by: 1)
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        moveSelection(by: -1)
                        return .handled
                    }
                    .onKeyPress(.escape) {
                        dismiss()
                        return .handled
                    }
                    .accessibilityIdentifier("quick-switcher-field")
                Button("Close") { dismiss() }
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .buttonStyle(.haloPress)
                    .padding(.horizontal, HaloSpacing.s)
                    .padding(.vertical, HaloSpacing.xs)
                    .frame(minHeight: 44)
                    .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous))
            }
            .padding(.horizontal, HaloSpacing.l)
            .padding(.vertical, HaloSpacing.m)

            Divider()

            ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: HaloSpacing.xxs) {
                    if filtered.isEmpty {
                        EmptyState(
                            icon: "magnifyingglass",
                            title: String(localized: "No matches"),
                            message: String(localized: "Try a different chat or service name.")
                        )
                        .padding(.vertical, HaloSpacing.xl)
                    } else {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { index, item in
                            let isSelected = index == min(selectedIndex, max(filtered.count - 1, 0))
                            Button {
                                dismiss()
                                item.action()
                            } label: {
                                HStack(spacing: HaloSpacing.m) {
                                    Image(systemName: item.symbol)
                                        .font(HaloTypography.body)
                                        .foregroundStyle(isSelected ? HaloColor.accent : HaloColor.textSecondary)
                                        .frame(width: 28, height: 28)
                                        .background(
                                            (isSelected ? HaloColor.accent : HaloColor.textSecondary).opacity(0.12),
                                            in: RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                                        )
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title)
                                            .font(HaloTypography.bodyEmphasis)
                                            .foregroundStyle(HaloColor.textPrimary)
                                            .lineLimit(1)
                                        Text(item.subtitle)
                                            .font(HaloTypography.caption)
                                            .foregroundStyle(HaloColor.textSecondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: HaloSpacing.s)
                                    Text(item.badge)
                                        .font(HaloTypography.caption)
                                        .foregroundStyle(HaloColor.textSecondary)
                                        .padding(.horizontal, HaloSpacing.s)
                                        .padding(.vertical, 3)
                                        .background(HaloColor.bgSecondary, in: .capsule)
                                }
                                .padding(.horizontal, HaloSpacing.m)
                                .padding(.vertical, HaloSpacing.s)
                                .background(
                                    isSelected
                                        ? HaloColor.accent.opacity(0.14)
                                        : (hoveredID == item.id ? HaloColor.textPrimary.opacity(0.05) : Color.clear),
                                    in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                            }
                            .buttonStyle(.haloPressRow)
                            .id(index)
                            .onHover { hovering in
                                hoveredID = hovering ? item.id : (hoveredID == item.id ? nil : hoveredID)
                                if hovering { selectedIndex = index }
                            }
                            #if os(iOS)
                            .hoverEffect(.highlight)
                            #endif
                        }
                    }
                }
                .padding(HaloSpacing.s)
            }
            .onChange(of: selectedIndex) { _, next in
                proxy.scrollTo(next, anchor: .center)
            }
            }
        }
        .background(HaloColor.bgPrimary)
        .frame(idealWidth: 520, idealHeight: 420)
        .onAppear { searchFocused = true }
        .onChange(of: query) { _, _ in selectedIndex = 0 }
        .accessibilityIdentifier("quick-switcher")
    }

    private func moveSelection(by delta: Int) {
        guard !filtered.isEmpty else { return }
        selectedIndex = min(max(selectedIndex + delta, 0), filtered.count - 1)
    }

    private func openSelected() {
        let list = filtered
        guard !list.isEmpty else { return }
        let idx = min(max(selectedIndex, 0), list.count - 1)
        let target = list[idx]
        dismiss()
        target.action()
    }
}
