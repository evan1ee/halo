#if canImport(UIKit) && DEBUG
import SwiftUI
import UIKit

/// Debug-only probe for the composer's real on-screen motion (docs/features/COMPOSER_PANELS.md AC-CP1).
///
/// XCUITest waits for animations to finish before it reads a frame, so it can't see a wobble during a keyboard/panel swap.
/// With the launch argument `-halo.debug.composerTrace YES`, a 1×1 marker inside the composer records its window position
/// from the *presentation* layer on every display frame (the position actually drawn, mid-animation included) and exposes
/// the last 240 frames as the accessibility value of the element `composer-trace` ("t@y,t@y,…", newest last; `t` is the
/// display frame's timestamp in milliseconds, so two traces can be matched frame by frame). Nothing is
/// recorded or shown otherwise, and Release builds don't contain it.
public struct ComposerMotionTrace: UIViewRepresentable {
    public static var isEnabled: Bool { UserDefaults.standard.bool(forKey: "halo.debug.composerTrace") }

    private let identifier: String
    private let scrollViewIdentifier: String?

    /// - Parameter identifier: the trace element's accessibility identifier.
    /// - Parameter scrollViewIdentifier: when set, the trace records where the bottom of that scroll view's content is drawn
    ///   (window y) instead of the marker's own position: the conversation's messages must move with the composer while the
    ///   keyboard moves, whichever rows are on screen (`timeline-trace`, COMPOSER_PANELS AC-CP1).
    public init(identifier: String = "composer-trace", scrollViewIdentifier: String? = nil) {
        self.identifier = identifier
        self.scrollViewIdentifier = scrollViewIdentifier
    }

    public func makeUIView(context: Context) -> TraceView { TraceView(identifier: identifier, scrollViewIdentifier: scrollViewIdentifier) }
    public func updateUIView(_ uiView: TraceView, context: Context) {}

    public final class TraceView: UIView {
        private var link: CADisplayLink?
        private var samples: [(time: Int, y: Double)] = []
        private static let capacity = 240

        private let scrollViewIdentifier: String?
        private weak var scrollView: UIScrollView?

        init(identifier: String, scrollViewIdentifier: String?) {
            self.scrollViewIdentifier = scrollViewIdentifier
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = true
            accessibilityIdentifier = identifier
            accessibilityLabel = "Composer trace"  // l10n:exempt: debug trace
        }

        required init?(coder: NSCoder) { nil }

        override public var accessibilityValue: String? {
            get { samples.map { "\($0.time)@" + String(format: "%.1f", $0.y) }.joined(separator: ",") }
            set {}
        }

        override public func didMoveToWindow() {
            super.didMoveToWindow()
            link?.invalidate()
            link = nil
            guard window != nil else { return }
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
        }

        @objc private func tick(_ link: CADisplayLink) {
            guard let window, let presented = layer.presentation() else { return }
            let target = window.layer.presentation() ?? window.layer
            let y: Double
            if let scrollViewIdentifier {
                guard let scroll = scrollView ?? findScrollView(scrollViewIdentifier) else { return }
                scrollView = scroll
                // The content's bottom as drawn: the scroll view's presentation bounds carry the animated content offset.
                let scrollLayer = scroll.layer.presentation() ?? scroll.layer
                let bottom = CGPoint(x: 0, y: scroll.contentSize.height)
                y = Double(scrollLayer.convert(bottom, to: target).y)
            } else {
                y = Double(presented.convert(CGPoint.zero, to: target).y)
            }
            samples.append((Int((link.timestamp * 1000).rounded()), y))
            if samples.count > Self.capacity { samples.removeFirst(samples.count - Self.capacity) }
        }

        /// The scroll view with this accessibility identifier; SwiftUI doesn't always put the identifier on a UIKit view, so
        /// otherwise the tallest collection view under the nearest ancestor that has one (the conversation's list, not the
        /// chat list kept under it in the navigation stack).
        private func findScrollView(_ identifier: String) -> UIScrollView? {
            func all(in view: UIView) -> [UIScrollView] {
                ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(all)
            }
            var ancestor = superview
            while let view = ancestor {
                let found = all(in: view)
                if let tagged = found.first(where: { $0.accessibilityIdentifier == identifier }) { return tagged }
                if let list = found.filter({ $0 is UICollectionView }).max(by: { $0.bounds.height < $1.bounds.height }) { return list }
                ancestor = view.superview
            }
            return nil
        }
    }
}
#endif
