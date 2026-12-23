#if canImport(UIKit)
import HaloDesignSystem
import SwiftUI
import UIKit

/// One photo or video of the Gallery grid: a square thumbnail, a check numbered in pick order, a video's length.
struct LibraryCell: View {
    let item: PhotoLibraryItem
    /// The pick order (1…), when checked.
    let number: Int?
    let index: Int
    let toggle: () -> Void

    @Environment(\.photoLibrary) private var library
    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    var body: some View {
        Button(action: toggle) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        HaloColor.textSecondary.opacity(0.12)
                    }
                }
                .overlay { if number != nil { HaloColor.mediaBackdrop.opacity(0.18) } }
                .clipped()
                .overlay(alignment: .bottomLeading) {
                    if item.isVideo {
                        Label(Self.length(item.duration), systemImage: "video.fill")
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.mediaOverlayForeground)
                            .shadow(color: HaloColor.mediaBackdrop.opacity(0.5), radius: 2)
                            .padding(HaloSpacing.xs)
                    }
                }
                .overlay(alignment: .topTrailing) { check.padding(HaloSpacing.xs) }
                .contentShape(.rect)
        }
        .buttonStyle(.haloPress)
        .task(id: item.id) { image = await library.thumbnail(item.id, Int(160 * displayScale)) }
        .accessibilityLabel(item.isVideo
            ? String(localized: "Video, \(Self.length(item.duration))", bundle: .module)
            : String(localized: "Photo", bundle: .module))
        .accessibilityAddTraits(number != nil ? [.isSelected] : [])
        .accessibilityIdentifier("library-item-\(index)")
    }

    private var check: some View {
        ZStack {
            Circle().fill(number == nil ? HaloColor.mediaBackdrop.opacity(0.18) : HaloColor.accent)
            Circle().strokeBorder(HaloColor.mediaOverlayForeground, lineWidth: 1.5)
            if let number {
                Text(number, format: .number).font(HaloTypography.captionEmphasis).foregroundStyle(HaloColor.onAccent)
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }

    static func length(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// A square of the Gallery grid that isn't a photo: more photos for a limited access, or the system picker without access.
struct GalleryActionTile: View {
    let symbol: String
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: HaloSpacing.xs) {
                Image(systemName: symbol).font(HaloTypography.title)
                Text(title).font(HaloTypography.caption).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            }
            .foregroundStyle(HaloColor.textSecondary)
            .padding(HaloSpacing.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .background(HaloColor.textSecondary.opacity(0.12))
            .contentShape(.rect)
        }
        .buttonStyle(.haloPress)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier)
    }
}
#endif
