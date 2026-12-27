import HaloDesignSystem
import SwiftUI

/// One of several choices where one holds: a title, what it means, and a mark on the one that holds.
struct RoomChoiceRow: View {
    let title: String
    let detail: String
    let isSelected: Bool
    let isSaving: Bool

    var body: some View {
        HStack(alignment: .center, spacing: HaloSpacing.m) {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(title).font(HaloTypography.body).foregroundStyle(HaloColor.textPrimary)
                Text(detail).font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: HaloSpacing.s)
            if isSaving {
                ProgressView().controlSize(.small).accessibilityLabel(String(localized: "Saving", bundle: .module))
            } else if isSelected {
                Image(systemName: "checkmark").font(HaloTypography.bodyEmphasis).foregroundStyle(HaloColor.accent).accessibilityHidden(true)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
