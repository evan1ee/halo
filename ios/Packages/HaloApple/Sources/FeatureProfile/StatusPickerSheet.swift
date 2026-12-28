#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Chooses a status from `StatusEmojiCatalog`, one tap. There is no keyboard or search: nothing outside the list can be picked.
struct StatusPickerSheet: View {
    let selected: String?
    /// A `nil` emoji removes the status.
    let onChoose: (String?, StatusDuration) -> Void
    @State private var duration = StatusDuration.never
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.xxs), count: dynamicTypeSize.isAccessibilitySize ? 4 : 8)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HaloSpacing.l) {
                    VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                        header(String(localized: "Clear after", bundle: .module))
                        Picker(String(localized: "Clear after", bundle: .module), selection: $duration) {
                            Text("Never", bundle: .module).tag(StatusDuration.never)
                            Text("30 min", bundle: .module).tag(StatusDuration.halfHour)
                            Text("1 hour", bundle: .module).tag(StatusDuration.hour)
                            Text("Today", bundle: .module).tag(StatusDuration.today)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("status-duration")
                    }
                    ForEach(StatusEmojiCatalog.Category.allCases, id: \.self) { category in
                        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                            header(title(of: category))
                            LazyVGrid(columns: columns, spacing: HaloSpacing.xxs) {
                                ForEach(category.emoji, id: \.self) { button($0) }
                            }
                        }
                    }
                }
                .padding(.horizontal, HaloSpacing.l)
                .padding(.vertical, HaloSpacing.s)
            }
            .navigationTitle(Text("Status", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { dismiss() }
                }
                if selected != nil {
                    ToolbarItem(placement: .destructiveAction) {
                        Button(String(localized: "Remove", bundle: .module), role: .destructive) { choose(nil) }
                            .accessibilityIdentifier("picker-remove-status")
                    }
                }
            }
        }
        .presentationDetents([.fraction(0.75), .large])
        .presentationDragIndicator(.visible)
    }

    private func choose(_ emoji: String?) {
        onChoose(emoji, duration)
        dismiss()
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(HaloTypography.captionEmphasis)
            .foregroundStyle(HaloColor.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    private func button(_ emoji: String) -> some View {
        let isSelected = emoji == selected
        let shape = RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
        return Button { choose(emoji) } label: {
            Text(emoji)
                .font(HaloTypography.title)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isSelected ? Color.accentColor.opacity(0.18) : .clear, in: shape)
                .overlay { if isSelected { shape.strokeBorder(Color.accentColor, lineWidth: 2) } }
                .contentShape(shape)
        }
        .buttonStyle(.haloPress)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("status-\(emoji)")
    }

    private func title(of category: StatusEmojiCatalog.Category) -> String {
        switch category {
        case .mood: String(localized: "Mood & emotions", bundle: .module)
        case .energy: String(localized: "Energy & wellbeing", bundle: .module)
        case .work: String(localized: "Work & focus", bundle: .module)
        case .activities: String(localized: "Activities & hobbies", bundle: .module)
        case .social: String(localized: "Social & availability", bundle: .module)
        case .travel: String(localized: "Travel & life", bundle: .module)
        }
    }
}
#endif
