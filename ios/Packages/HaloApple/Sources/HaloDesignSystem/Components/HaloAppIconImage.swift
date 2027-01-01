import SwiftUI

/// An app icon as the Home Screen draws it.
public struct HaloAppIconImage: View {
    /// The primary icon's picture. An app can't load its icon's artwork reliably, so the app's catalogue holds a copy.
    public static let primaryAsset = "AppIconPreview-Halo"

    private let asset: String
    private let size: CGFloat

    public init(asset: String = Self.primaryAsset, size: CGFloat) {
        self.asset = asset
        self.size = size
    }

    public var body: some View {
        Image(asset, bundle: .main)
            .resizable()
            .frame(width: size, height: size)
            // The picture is already cut to the system's shape; the shadow gives a white icon an edge on a white page.
            .shadow(color: .black.opacity(0.18), radius: size * 0.03, y: size * 0.01)
    }
}
