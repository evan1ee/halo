import SwiftUI

/// Two sample messages in the chosen colours on the chosen background, so a look can be judged before going back to a chat.
public struct ChatLookPreview: View {
    private let backdrop: RoomBackdrop?

    public init(backdrop: RoomBackdrop? = nil) { self.backdrop = backdrop }

    public var body: some View {
        VStack(spacing: HaloSpacing.s) {
            Text("Today", bundle: .module).font(HaloTypography.caption).foregroundStyle(HaloColor.textSecondary).haloBackdropChip()
            bubble(String(localized: "How does this look?", bundle: .module), isOwn: false)
            bubble(String(localized: "Just right.", bundle: .module), isOwn: true)
        }
        .padding(HaloSpacing.l)
        .frame(maxWidth: .infinity, minHeight: 200)
        .environment(\.hasRoomBackdrop, backdrop != nil)
        .background {
            if let backdrop { RoomBackdropView(backdrop) } else { HaloColor.bgPrimary }
        }
        .clipShape(.rect(cornerRadius: HaloRadius.bubble, style: .continuous))
        .accessibilityHidden(true)
    }

    private func bubble(_ message: String, isOwn: Bool) -> some View {
        Text(message).font(HaloTypography.body).foregroundStyle(HaloColor.textPrimary)
            .padding(.horizontal, HaloSpacing.m).padding(.vertical, HaloSpacing.s)
            .background(HaloBubbleFill(isOwn: isOwn), in: .rect(cornerRadius: HaloRadius.bubble, style: .continuous))
            .haloBackdropBase(cornerRadius: HaloRadius.bubble)
            .frame(maxWidth: .infinity, alignment: isOwn ? .trailing : .leading)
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
