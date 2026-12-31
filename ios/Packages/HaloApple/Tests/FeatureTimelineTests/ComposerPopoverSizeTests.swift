#if canImport(UIKit)
import HaloDesignSystem
import SwiftUI
import Testing
import UIKit
@testable import FeatureTimeline

@MainActor
@Suite("Composer popover size (iPad and Mac)")
struct ComposerPopoverSizeTests {
    @Test("the panel gives way when there is less height, as above the keyboard, and never grows past its own")
    func heightGivesWay() {
        let host = UIHostingController(rootView: Color.clear.composerPopoverSize())
        host.safeAreaRegions = []
        func fitted(_ height: CGFloat) -> CGSize { host.sizeThatFits(in: CGSize(width: 1000, height: height)) }
        #expect(fitted(300).height <= 300)
        #expect(fitted(2000).height == HaloLayout.composerPopoverHeight)
        #expect(fitted(2000).width == HaloLayout.composerPopoverWidth)
    }
}
#endif
