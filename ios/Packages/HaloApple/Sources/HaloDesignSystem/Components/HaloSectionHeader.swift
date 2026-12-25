import SwiftUI

/// Standard accessible uppercase section header used outside native `List` section headers.
public struct HaloSectionHeader: View {
    private let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .font(HaloTypography.captionEmphasis)
            .foregroundStyle(HaloColor.textSecondary)
            .textCase(.uppercase)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
