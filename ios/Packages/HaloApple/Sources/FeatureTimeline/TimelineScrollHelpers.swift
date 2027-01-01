import Foundation
#if canImport(SwiftUI)
import HaloDesignSystem
import SwiftUI
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Preserves the reader's scroll position when older history pages are prepended while scrolled up.
enum PrependedAnchor {
    static let timelineStartText = String(localized: "This is the start of the conversation.", bundle: .module)

    /// Returns the first stable row ID suitable for anchoring across back-pagination.
    /// Skips synthetic date dividers, read markers, the timeline-start banner, and collapsible settings rows
    /// because those can be deleted, recreated, or merged when earlier events on the same day prepend.
    static func firstStableID(in rows: [TimelineRow]) -> String? {
        rows.first { row in
            row.style != .divider
                && row.style != .marker
                && row.text != TimelineViewModel.settingsText
                && row.text != timelineStartText
        }?.id ?? rows.first { $0.style != .divider && $0.style != .marker }?.id
    }

    /// Returns the row ID to re-anchor at `.top` when older messages are prepended above the reader's position.
    /// Only fires after initial landing, when not following the bottom and not actively dragging, and only when the
    /// previous first stable row was pushed down into `rowIDs` (not replaced by a full reset).
    static func anchor(
        oldFirst: String?,
        newFirst: String?,
        rowIDs: [String],
        landed: Bool,
        pinnedToBottom: Bool,
        interacting: Bool
    ) -> String? {
        guard landed, !pinnedToBottom, !interacting,
              let oldFirst, let newFirst, oldFirst != newFirst else { return nil }
        guard let index = rowIDs.firstIndex(of: oldFirst), index > 0 else { return nil }
        return oldFirst
    }
}


/// Keeps a short room anchored just above the composer instead of floating at the top of the screen, with
/// `contentMargins(.top, ..., for: .scrollContent)`.
///
/// Measured on iOS 26/27 (2026-11-23): a List's scroll-geometry `contentSize` includes that margin and its `contentInsets.top`
/// does not (margin 0 → 300 → 100 gave content 97 → 397 → 197 with the top inset fixed at 122). The room's own height is
/// therefore `contentHeight - currentMargin`, which the margin doesn't change, so the result is a fixed point. The earlier
/// formula assumed the opposite, flipped between two margins on every layout pass, and froze rooms holding only a few
/// events at 100 % CPU (founder report and device hang logs).
enum ShortRoomAlignment {
    /// Extra top margin needed to push short content down to the composer, or `0` when the room fills the screen or still has
    /// earlier history to load.
    static func topMargin(
        containerHeight: Double,
        topInset: Double,
        bottomInset: Double,
        contentHeight: Double,
        currentMargin: Double,
        canLoadEarlier: Bool
    ) -> Double {
        let roomHeight = contentHeight - currentMargin
        guard !canLoadEarlier, roomHeight > 0, containerHeight > 0 else { return 0 }
        let availableHeight = containerHeight - max(0, topInset) - bottomInset
        guard availableHeight > roomHeight else { return 0 }
        let margin = (availableHeight - roomHeight).rounded()
        return abs(margin - currentMargin) < 1 ? currentMargin : margin
    }

    /// Most margin changes allowed within one second while the viewport stays as it is; past that the margin is left
    /// alone (a layout loop guard).
    static let maximumChangesPerSecond = 8

    /// Counts the margin changes of one viewport. A loop is the margin feeding back into itself while nothing else moves;
    /// a keyboard or panel changes the viewport on every frame, and each of those frames needs its own margin. Counting
    /// them froze the margin part way through a closing keyboard and left the room that far off the composer.
    struct ChangeBudget: Equatable {
        private var viewport: [Double] = []
        private var changes: [Date] = []

        mutating func allows(_ geometry: ShortRoomGeometry, at now: Date) -> Bool {
            let seen = [geometry.containerHeight, geometry.topInset, geometry.bottomInset]
            if seen != viewport {
                viewport = seen
                changes = []
            }
            changes = changes.filter { now.timeIntervalSince($0) < 1 } + [now]
            return changes.count <= ShortRoomAlignment.maximumChangesPerSecond
        }
    }
}

struct ShortRoomGeometry: Equatable {
    let containerHeight: Double
    let topInset: Double
    let bottomInset: Double
    let contentHeight: Double
    let canLoadEarlier: Bool
}

/// Where the conversation's scroll view is, as one geometry callback saw it.
struct TimelineViewport: Equatable {
    var offsetY: Double
    var contentHeight: Double
    var containerWidth: Double
    var containerHeight: Double
    var topInset: Double
    var bottomInset: Double

    /// The content's y at the viewport's bottom edge (just above the composer).
    var visibleBottom: Double { offsetY + containerHeight - bottomInset }
    /// The content offset that shows the content's end at the viewport's bottom edge.
    var bottomOffset: Double { max(-topInset, contentHeight + bottomInset - containerHeight) }
    /// The content's end is (within 8 pt) at the viewport's bottom edge.
    var isAtBottom: Bool { contentHeight + bottomInset - (offsetY + containerHeight) <= 8 }
}

/// Keeps what the reader sees just above the composer in place when the viewport's bottom edge moves: the keyboard or a
/// panel opening and closing, the message field growing a line.
///
/// The edge moves two ways, measured per frame on an iPhone 16 (2026-11-30): opening, SwiftUI grows the list's bottom inset
/// frame by frame (90 → 384 pt); closing, it shrinks the list's frame and grows it back. Its bottom scroll anchor followed
/// only at the newest message, and coarsely: near the end of the keyboard's motion it moved the offset every few frames
/// (a 6.7 pt flicker) and stopped 5 pt short (a 5.7 pt creep afterwards). Scrolled up into history nothing followed: the
/// keyboard covered 294 pt of what the reader was reading. One rule for every position instead: the edge moved by `d`, the
/// offset moves by `d` in the same layout pass, so the messages and the composer move as one, whatever the animation.
enum ViewportEdgeFollow {
    /// The content offset that keeps the content at the viewport's bottom edge where it was (at the newest message: the
    /// content's end at the edge), or `nil` when the edge didn't move, the width changed (a rotation re-flows the rows, so
    /// positions don't carry over), or the offset is already there. Not for a list the user or an animation is scrolling.
    ///
    /// `bottomAligned`: a room with no earlier history to load sits just above the composer while it is short
    /// (`ShortRoomAlignment`), so content that was at the edge stays there even above the list's top. The keyboard closing
    /// shrinks the list's frame and grows it back, and the margin that holds a short room down comes from SwiftUI geometry,
    /// which was seen to report nothing until the end while the offset stayed clamped at the top: the messages then stayed
    /// still while the composer moved 294 pt, and jumped down afterwards.
    static func offset(from old: TimelineViewport, to new: TimelineViewport, bottomAligned: Bool = false) -> Double? {
        guard abs(new.containerWidth - old.containerWidth) < 0.5 else { return nil }
        let oldEdge = old.containerHeight - old.bottomInset
        let newEdge = new.containerHeight - new.bottomInset
        // Exact, not rounded: the keyboard's spring ends in steps of a fraction of a point, and skipping those left the
        // content 1.7 pt behind the composer.
        guard abs(newEdge - oldEdge) > 0.01 else { return nil }
        // Always move by the exact edge delta (`old.visibleBottom - newEdge`): snapping via `old.isAtBottom`'s 8 pt tolerance
        // jumped the content by several points on frame 1 whenever a room opened slightly shy of `bottomOffset`.
        let kept = old.visibleBottom - newEdge
        let above = bottomAligned && old.isAtBottom && kept < -new.topInset
        let target = above ? kept : min(max(kept, -new.topInset), new.bottomOffset)
        return abs(target - new.offsetY) > 0.01 ? target : nil
    }
}

/// Keeps the newest message in place when the content's height changes: a message arriving, an older one growing (an edit, a
/// reaction, a picture), estimated row heights becoming real. Answered by SwiftUI's geometry callback, the correction came a
/// frame after the change, and for that frame the newest messages were behind the composer.
enum ContentEndFollow {
    /// The content offset that shows the content's end again, or `nil` when it wasn't shown before or still is.
    static func offset(from old: TimelineViewport, to new: TimelineViewport) -> Double? {
        guard old.isAtBottom, abs(new.containerWidth - old.containerWidth) < 0.5,
              abs(new.contentHeight - old.contentHeight) > 0.01 else { return nil }
        return abs(new.bottomOffset - new.offsetY) > 0.01 ? new.bottomOffset : nil
    }
}

/// The row a reader was at when another page covered the chat, so the same row is shown on return.
///
/// Older history also arrives while the chat is covered: Room info loads it to find the chat's photos, and both share the
/// room's timeline. A list off screen ignores `scrollTo`, kept its offset and so came back some 20 messages away.
struct HeldPlace: Equatable {
    /// List items below the held one. Counted from the end because history arrives above, where the "Load earlier" row, day
    /// dividers and merged rows also come and go.
    let itemsBelow: Int
    /// The newest row then; rows after it arrived while the chat was covered.
    let lastRowID: String
    /// The held item's top, relative to the content offset.
    let top: Double

    /// The held row's item among `itemCount` list items now, or `nil` when it can't be told any more.
    func item(itemCount: Int, rowIDs: [String]) -> Int? {
        guard let last = rowIDs.lastIndex(of: lastRowID) else { return nil }
        let item = itemCount - 1 - itemsBelow - (rowIDs.count - 1 - last)
        return (0..<itemCount).contains(item) ? item : nil
    }
}

/// Coordinates bottom-pinning and programmatic jump-to-bottom so tapping the floating down-arrow during an ongoing
/// deceleration or scroll animation isn't immediately cancelled by intermediate non-bottom geometry callbacks.
struct BottomFollowState: Equatable {
    var pinnedToBottom = true
    var jumpingToBottom = false

    mutating func beginJumpToBottom() {
        pinnedToBottom = true
        jumpingToBottom = true
    }

    mutating func cancelJumpToBottom() {
        jumpingToBottom = false
    }

    mutating func detach() {
        pinnedToBottom = false
        jumpingToBottom = false
    }

    mutating func onUserInteractionStarted(atBottom: Bool) {
        jumpingToBottom = false
        if !atBottom {
            pinnedToBottom = false
        }
    }

    /// Processes a scroll-geometry update and returns `true` when the list should re-anchor to the bottom row.
    mutating func onScrollGeometryChanged(atBottom: Bool, scrollMoving: Bool) -> Bool {
        if atBottom {
            pinnedToBottom = true
            jumpingToBottom = false
            return false
        }
        if jumpingToBottom {
            // Keep pinned while the jump-to-bottom task is converging so in-flight deceleration doesn't wipe it out.
            return false
        }
        if scrollMoving {
            pinnedToBottom = false
            return false
        }
        return pinnedToBottom
    }
}

/// The down-arrow's scroll to the newest message: one animation, left to finish. Asking for it again while it runs starts
/// it over from zero speed, which showed as a stop-and-go scroll (a pause every 100 ms, iOS 27 simulator).
enum JumpToBottom {
    @MainActor
    static func run(
        scroll: () -> Void,
        position: () -> Double?,
        isAtBottom: () -> Bool,
        settle: () -> Void,
        pause: (Duration) async -> Void
    ) async {
        scroll()
        await pause(.milliseconds(120))  // the animation has begun
        // The end is seen in the position: a `List` reports no scroll phase for its own `scrollTo` (iOS 27 simulator). Two
        // unchanged readings, so that one dropped frame doesn't pass for the end.
        var last = position()
        var still = 0
        for _ in 0..<40 where still < 2 {  // at most 2 s
            await pause(.milliseconds(50))
            if Task.isCancelled { return }
            let now = position()
            still = now == last ? still + 1 : 0
            last = now
        }
        // A lazy list estimates the heights of rows it hasn't laid out, so the animation can land short.
        for _ in 0..<8 {
            if Task.isCancelled || isAtBottom() { return }
            settle()
            await pause(.milliseconds(100))
        }
    }
}

#if canImport(SwiftUI)
/// A `ButtonStyle` that applies no touch-down highlight/dimming effect so placing a finger on an image, map, or
/// reply quote inside a `List` to begin scrolling never flashes a tap effect, while still letting `UIScrollView`
/// cancel the button cleanly on vertical drags.
struct ScrollFriendlyTapButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

/// Attaches a scroll-safe long-press gesture that never delays or blocks `UIScrollView` vertical panning and never
/// mutates view state on touch-down (preventing the tap/scale flash when scrolling over images, maps, or messages).
///
/// While a recognized press is held the content is disabled: otherwise a `Button` inside the bubble (location, link preview,
/// card) also fires when the finger lifts. A UIKit recognizer can't cancel it (`cancelsTouchesInView` has no effect on
/// SwiftUI's own buttons).
struct ScrollSafeLongPressModifier: ViewModifier {
    let enabled: Bool
    let onTrigger: () -> Void
    @State private var held = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        #if canImport(UIKit)
        if enabled {
            content
                .disabled(held)
                // Only once the press counts, so scrolling over messages still moves nothing.
                .scaleEffect(held && !reduceMotion ? 0.95 : 1)
                .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: held)
                .gesture(ScrollSafeLongPress(held: $held, onTrigger: onTrigger))
        } else {
            content
        }
        #else
        if enabled {
            content.onLongPressGesture(minimumDuration: 0.4, maximumDistance: 10, perform: onTrigger)
        } else {
            content
        }
        #endif
    }
}

#if canImport(UIKit)
private struct ScrollSafeLongPress: UIGestureRecognizerRepresentable {
    @Binding var held: Bool
    let onTrigger: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.4
        recognizer.allowableMovement = 10
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began:
            held = true
            onTrigger()
        case .ended, .cancelled, .failed:
            // On the next turn: the button under the finger handles the same lift and must still find itself disabled.
            Task { @MainActor in held = false }
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}
#endif
#endif

#if canImport(UIKit)
/// The conversation list's UIKit scroll view. SwiftUI's `List` can't move its content by an offset (`ScrollPosition`'s
/// `scrollTo(y:)` does nothing on it, and binding one switches its bottom anchor off; tried 2026-11-30), so
/// `ViewportEdgeFollow` sets the offset here.
@MainActor
final class TimelineScrollViewHandle {
    private weak var found: UIScrollView?
    weak var locator: TimelineScrollViewLocator.LocatorView?
    private var observer: EdgeObserver?
    private var contentObservation: NSKeyValueObservation?
    /// The viewport as last seen, the baseline of `ViewportEdgeFollow`; kept current while scrolling too.
    private var last: TimelineViewport?
    /// Whether the edge rule applies now: the room has landed and nothing is scrolling the list.
    var followsEdge = false
    /// Whether the list follows the newest message now (`ContentEndFollow`).
    var followsEnd = false
    /// Whether the room hugs the composer while it is short: no earlier history to load (`ViewportEdgeFollow`).
    var bottomAligned = false

    /// The list's scroll view, looked up again once the list has been laid out if it wasn't there yet.
    var scrollView: UIScrollView? {
        if found?.window == nil {
            found = locator?.locate()
            last = nil
            observer?.removeFromSuperview()
            observer = nil
            contentObservation = nil
        }
        return found
    }

    var offsetY: Double? { scrollView.map { Double($0.contentOffset.y) } }

    /// Leaves what the list shows now on top of it for `duration`, while other rows are placed underneath. Touches pass through.
    func keepPicture(for duration: Duration) {
        guard let scrollView, let container = scrollView.superview,
              let picture = scrollView.snapshotView(afterScreenUpdates: false) else { return }
        picture.frame = scrollView.frame
        picture.isUserInteractionEnabled = false
        picture.accessibilityElementsHidden = true
        container.insertSubview(picture, aboveSubview: scrollView)
        // The rows underneath show through a picture without a background (the chat's wallpaper is behind the list).
        scrollView.alpha = 0
        Task {
            try? await Task.sleep(for: duration)
            scrollView.alpha = 1
            picture.removeFromSuperview()
        }
    }

    /// Ends a fling or a running scroll animation where it is.
    func stopScrolling() {
        guard let scrollView else { return }
        setOffsetY(Double(scrollView.contentOffset.y))
    }

    /// Sets the content offset now, without animation.
    func setOffsetY(_ y: Double) {
        guard let scrollView else { return }
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: y), animated: false)
        last = TimelineViewport(scrollView)
    }

    /// Moves the list to its content's end now and, one main-actor turn later, reports where the list really is. `false` when
    /// there is no list to move yet.
    ///
    /// The report doesn't come from SwiftUI: a move made inside a scroll-geometry action is sometimes never measured again
    /// (seen when two measurements fall in one frame, as row heights settle in a chat being opened), and the chat then took
    /// a list at its end for one that is scrolled up. One turn later, because the move can lay out rows that change the height.
    func moveToEnd(thenReport report: @escaping @MainActor (BottomGap) -> Void) -> Bool {
        guard let scrollView else { return false }
        let viewport = TimelineViewport(scrollView)
        setOffsetY(viewport.bottomOffset)
        Task { [weak self] in
            guard let list = self?.scrollView else { return }  // the chat was closed meanwhile
            report(BottomGap(TimelineViewport(list)))
        }
        return true
    }

    /// The row in the middle of what the reader sees, to `restore` later. Not the topmost: the first loaded row changes
    /// height once an older message of the same sender is above it.
    func currentPlace(lastRowID: String) -> HeldPlace? {
        guard let list = scrollView as? UICollectionView, list.numberOfSections == 1 else { return nil }
        let visible = list.bounds.inset(by: list.adjustedContentInset)
        let shown = list.indexPathsForVisibleItems.compactMap { list.layoutAttributesForItem(at: $0) }
        guard let middle = shown.min(by: { abs($0.frame.midY - visible.midY) < abs($1.frame.midY - visible.midY) }) else { return nil }
        return HeldPlace(
            itemsBelow: list.numberOfItems(inSection: 0) - 1 - middle.indexPath.item, lastRowID: lastRowID,
            top: Double(middle.frame.minY - list.contentOffset.y))
    }

    /// Puts the row of `place` back where it was.
    func restore(_ place: HeldPlace, rowIDs: [String]) {
        guard let list = scrollView as? UICollectionView, list.numberOfSections == 1,
              let item = place.item(itemCount: list.numberOfItems(inSection: 0), rowIDs: rowIDs) else { return }
        // Rows not laid out yet have estimated heights: each pass lays out the rows around the place and corrects it.
        for _ in 0..<4 {
            guard let row = list.layoutAttributesForItem(at: IndexPath(item: item, section: 0)) else { return }
            let target = Double(row.frame.minY) - place.top
            guard abs(target - Double(list.contentOffset.y)) > 0.5 else { return }
            setOffsetY(target)
            list.layoutIfNeeded()
        }
    }

    /// The viewport may have moved: SwiftUI changed the list's bottom inset (its geometry callback reports each frame of
    /// that) or resized its frame (it reports only the final size, while UIKit's frame grows frame by frame, so the
    /// `EdgeObserver` inside the scroll view reports those). Applies `ViewportEdgeFollow` in the same layout pass.
    func viewportChanged() {
        guard let scroll = scrollView else { return }
        if observer == nil {
            let watch = EdgeObserver { [weak self] in self?.viewportChanged() }
            scroll.addSubview(watch)
            watch.frame = CGRect(x: 0, y: 0, width: 1, height: scroll.bounds.height)
            observer = watch
            // Told within the layout pass that changes the height, before it is drawn.
            contentObservation = scroll.observe(\.contentSize) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.contentChanged() }
            }
        }
        let now = TimelineViewport(scroll)
        guard followsEdge, let old = last,
              let target = ViewportEdgeFollow.offset(from: old, to: now, bottomAligned: bottomAligned) else {
            last = now
            return
        }
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: target), animated: false)
        var updated = TimelineViewport(scroll)
        // Keep the unrounded target when UIKit only pixel-snapped it, so sub-half-pixel spring tail steps accumulate
        // cleanly across frames instead of being discarded on every layout pass.
        if abs(updated.offsetY - target) <= 1 { updated.offsetY = target }
        last = updated
    }

    private func contentChanged() {
        guard followsEnd, let scroll = scrollView, let old = last,
              let target = ContentEndFollow.offset(from: old, to: TimelineViewport(scroll)) else { return }
        setOffsetY(target)
    }

    /// A 1-pt wide, invisible view resized with the scroll view (autoresizing), so UIKit tells it about every change of the
    /// scroll view's height in the layout pass that made it.
    private final class EdgeObserver: UIView {
        private let onResize: () -> Void
        private var height: CGFloat = 0

        init(onResize: @escaping () -> Void) {
            self.onResize = onResize
            super.init(frame: .zero)
            autoresizingMask = [.flexibleHeight]
            isUserInteractionEnabled = false
            isAccessibilityElement = false
            accessibilityElementsHidden = true
            alpha = 0
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.height != height else { return }
            height = bounds.height
            onResize()
        }
    }
}

extension TimelineViewport {
    @MainActor init(_ scroll: UIScrollView) {
        self.init(
            offsetY: Double(scroll.contentOffset.y), contentHeight: Double(scroll.contentSize.height),
            containerWidth: Double(scroll.bounds.width), containerHeight: Double(scroll.bounds.height),
            topInset: Double(scroll.adjustedContentInset.top), bottomInset: Double(scroll.adjustedContentInset.bottom))
    }
}

/// Finds the list's scroll view for a `TimelineScrollViewHandle`. Placed as the list's background it lies inside the list's
/// frame (the scroll view itself reaches under the bars), so the scroll view is the nearest collection view that covers it.
struct TimelineScrollViewLocator: UIViewRepresentable {
    let handle: TimelineScrollViewHandle

    func makeUIView(context: Context) -> LocatorView {
        let view = LocatorView()
        handle.locator = view
        return view
    }

    func updateUIView(_ uiView: LocatorView, context: Context) { handle.locator = uiView }

    final class LocatorView: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        required init?(coder: NSCoder) { nil }

        func locate() -> UIScrollView? {
            guard let window, bounds.width > 0 else { return nil }
            let mine = convert(bounds, to: window)
            let center = CGPoint(x: mine.midX, y: mine.midY)
            func collectionViews(in view: UIView) -> [UICollectionView] {
                ((view as? UICollectionView).map { [$0] } ?? []) + view.subviews.flatMap(collectionViews)
            }
            var ancestor = superview
            while let view = ancestor {
                let covering = collectionViews(in: view).filter { candidate in
                    let frame = candidate.convert(candidate.bounds, to: window)
                    return frame.contains(center) && abs(frame.width - mine.width) < 1
                }
                if let list = covering.max(by: { $0.bounds.height < $1.bounds.height }) { return list }
                ancestor = view.superview
            }
            return nil
        }
    }
}
#endif
