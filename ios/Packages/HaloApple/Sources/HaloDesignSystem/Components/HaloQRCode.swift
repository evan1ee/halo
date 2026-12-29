import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// A QR code of raw bytes, as large as the space allows. Always black on white with its margin, also in Dark Mode: cameras don't
/// find an inverted code or one without a light border.
public struct HaloQRCode: View {
    private let image: CGImage?

    public init(data: Data) { image = Self.image(of: data) }

    public var body: some View {
        if let image {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.none)
                .aspectRatio(1, contentMode: .fit)
                .padding(HaloSpacing.m)
                .background(Color.white, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        }
    }

    /// One pixel per module, with the standard's border of a few modules.
    public static func image(of data: Data) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"  // l10n:exempt: Core Image's name of the level
        guard let output = filter.outputImage else { return nil }
        return CIContext(options: [.useSoftwareRenderer: true]).createCGImage(output, from: output.extent)
    }
}
