import SwiftUI

/// A received and a sent bubble, without words.
public struct BubblePairPicture: View {
    public init() {}

    public var body: some View {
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
