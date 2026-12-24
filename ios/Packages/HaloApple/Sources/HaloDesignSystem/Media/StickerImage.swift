#if canImport(UIKit)
import HaloFoundation
import ImageIO
import SwiftUI
import UIKit

/// Decoding and showing a sticker image, shared by the sticker panel and the timeline. A multi-frame image (GIF, animated WebP/PNG) plays only when
/// motion is allowed: Reduce Motion and Low Power Mode both show the first frame.
public enum StickerImage {
    /// Frame limit: bounds memory for a long animation (512 px stickers are ~1 MB a frame decoded).
    public static let maxFrames = 60

    @MainActor public static var motionAllowed: Bool { !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled }

    /// `true` for a GIF, APNG or WebP with more than one frame.
    public static func isAnimated(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetCount(source) > 1
    }

    /// The image for `data`: animated when `animated` and the data has several frames, else the first frame.
    public static func decode(_ data: Data, animated: Bool) -> UIImage? {
        HaloSignpost.measure(.imageDecode) { frames(data, animated: animated) }
    }

    private static func frames(_ data: Data, animated: Bool) -> UIImage? {
        guard animated, let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 1 else {
            return UIImage(data: data)  // decode: callers run this off the main thread and keep the result
        }
        var frames: [UIImage] = []
        var duration = 0.0
        for index in 0..<min(CGImageSourceGetCount(source), maxFrames) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: frame))
            duration += delay(source, index)
        }
        guard frames.count > 1 else { return UIImage(data: data) }  // decode: same
        return UIImage.animatedImage(with: frames, duration: max(duration, 0.1))
    }

    private static func delay(_ source: CGImageSource, _ index: Int) -> Double {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] else { return 0.1 }
        for key in [kCGImagePropertyGIFDictionary, kCGImagePropertyPNGDictionary, kCGImagePropertyWebPDictionary] {
            guard let dictionary = properties[key] as? [CFString: Any] else { continue }
            let unclamped = (dictionary["UnclampedDelayTime" as CFString] as? Double) ?? 0
            let clamped = (dictionary["DelayTime" as CFString] as? Double) ?? 0
            let value = unclamped > 0 ? unclamped : clamped
            if value > 0 { return value }
        }
        return 0.1
    }
}

/// A `UIImageView` that animates a multi-frame `UIImage` decoded off the main actor.
public struct AnimatedStickerView: View {
    let data: Data
    @State private var image: UIImage?

    public init(data: Data) { self.data = data }

    public var body: some View {
        AnimatedUIImageView(image: image)
            .task(id: data) {
                let allowed = StickerImage.motionAllowed
                let decoded = await Self.decodeAsync(data, animated: allowed)
                guard !Task.isCancelled else { return }
                image = decoded
            }
    }

    private nonisolated static func decodeAsync(_ data: Data, animated: Bool) async -> UIImage? {
        StickerImage.decode(data, animated: animated)
    }
}

private struct AnimatedUIImageView: UIViewRepresentable {
    let image: UIImage?

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        if view.image !== image {
            view.image = image
        }
    }
}
#endif
