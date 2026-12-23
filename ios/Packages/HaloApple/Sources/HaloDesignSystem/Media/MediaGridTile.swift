#if canImport(SwiftUI)
import SwiftUI

/// One square of a media grid: the picture once `load` has it, until then its blurred preview or a symbol.
public struct MediaGridTile<Reference: Hashable & Sendable>: View {
    private let symbol: String
    private let filename: String?
    private let isVideo: Bool
    private let blur: @MainActor () -> RGBAPlaceholderImage?
    private let reference: Reference?
    private let load: @MainActor () async -> Data?
    @State private var data: Data?

    /// - Parameters:
    ///   - filename: shown under the symbol for a file or audio, which has no picture.
    ///   - blur: the picture's blurred preview (its blurhash), drawn until the picture is there.
    ///   - reference: what `load` fetches; the tile loads again when it changes, and never for `nil`.
    public init(
        symbol: String, filename: String? = nil, isVideo: Bool = false, reference: Reference?,
        blur: @escaping @MainActor () -> RGBAPlaceholderImage?, load: @escaping @MainActor () async -> Data?
    ) {
        self.symbol = symbol
        self.filename = filename
        self.isVideo = isVideo
        self.blur = blur
        self.reference = reference
        self.load = load
    }

    public var body: some View {
        HaloColor.bgSecondary
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                #if canImport(UIKit)
                DecodedImage(data, maxPixel: ImagePipeline.Size.gridCell) { image in
                    image.resizable().scaledToFill()
                } placeholder: { placeholder }
                #else
                placeholder
                #endif
            }
            .clipped()
            .contentShape(.rect)
            .overlay(alignment: .bottomTrailing) {
                if isVideo {
                    Image(systemName: "video.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(HaloColor.mediaOverlayForeground)
                        .padding(4)
                        .background(HaloColor.mediaOverlayBackground, in: RoundedRectangle(cornerRadius: HaloRadius.small))
                        .padding(4)
                }
            }
            .task(id: reference) {
                data = nil
                guard reference != nil else { return }
                data = await load()
            }
    }

    private var placeholder: some View {
        ZStack {
            blur()
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                if let filename {
                    Text(filename)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 6)
                }
            }
        }
    }
}
#endif
