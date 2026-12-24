#if canImport(UIKit)
import Testing
import UIKit
@testable import FeatureTimeline

/// A chat being opened moves its list to the end from inside a scroll-geometry action, and SwiftUI sometimes never measured
/// that move: the list sat at its newest message under a "Jump to bottom" button that stayed. The move reports for itself.
@MainActor
@Suite("TimelineScrollViewHandle")
struct TimelineScrollViewHandleTests {
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    private let list = UICollectionView(
        frame: CGRect(x: 0, y: 0, width: 390, height: 844), collectionViewLayout: UICollectionViewFlowLayout())
    private let locator = TimelineScrollViewLocator.LocatorView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    private let handle = TimelineScrollViewHandle()

    /// The list as it was in the failing opening: 2163 pt of content under a 90 pt composer, showing its older part.
    private func showList() {
        list.contentInsetAdjustmentBehavior = .never
        list.contentInset = UIEdgeInsets(top: 101, left: 0, bottom: 90, right: 0)
        window.addSubview(list)
        window.addSubview(locator)
        list.contentSize = CGSize(width: 390, height: 2163)
        list.contentOffset = CGPoint(x: 0, y: 391)
        handle.locator = locator
    }

    @Test("moving to the end reports the list at its bottom, without a SwiftUI measurement", .timeLimit(.minutes(1)))
    func reportsTheEnd() async {
        showList()
        #expect(!BottomGap(TimelineViewport(list)).isAtBottom)
        let reported = await withCheckedContinuation { done in
            #expect(handle.moveToEnd { done.resume(returning: $0) })
        }
        #expect(list.contentOffset.y == 1409)
        #expect(reported == BottomGap(contentHeight: 2163, bottomInset: 90, visibleMaxY: 2253))
        #expect(reported.isAtBottom)
    }

    @Test("rows that grow because of the move are in the report, so the list is moved again", .timeLimit(.minutes(1)))
    func reportsWhatTheMoveLaidOut() async {
        showList()
        let reported = await withCheckedContinuation { done in
            _ = handle.moveToEnd { done.resume(returning: $0) }
            list.contentSize.height = 2340
        }
        #expect(reported.gap == 177 && !reported.isAtBottom)
    }

    @Test("without a list there is nothing to move, and nothing is reported")
    func noList() {
        #expect(!handle.moveToEnd { _ in Issue.record("reported a list that isn't there") })
    }
}
#endif
