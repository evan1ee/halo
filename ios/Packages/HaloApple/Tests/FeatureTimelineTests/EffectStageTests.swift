#if canImport(UIKit)
@testable import FeatureTimeline
import SwiftUI
import Testing
import UIKit

/// Where a full-screen effect plays: over the chat the reader sees, not the page hidden beneath the sidebar.
@MainActor
struct EffectStageTests {
    @Test func anEffectIsCentredOnTheChatBesideASidebar() {
        let frame = stage(insets: UIEdgeInsets(top: 0, left: 300, bottom: 0, right: 0))
        #expect(frame.minX == 300)
        #expect(frame.midX == 650)
        #expect(frame.minY == 0)
        #expect(frame.height == 700)
    }

    @Test func anEffectReachesBothEdgesOfAPhoneOnItsSide() {
        let frame = stage(insets: UIEdgeInsets(top: 0, left: 60, bottom: 0, right: 60))
        #expect(frame == CGRect(x: 0, y: 0, width: 1000, height: 700))
    }

    /// The effect's frame in a 1000 × 700 page with `insets` on top of whatever the window brings.
    private func stage(insets: UIEdgeInsets) -> CGRect {
        var frame = CGRect.null
        let controller = UIHostingController(rootView: Color.clear.overlay {
            Color.red
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
                .modifier(EffectStageModifier())
        })
        controller.additionalSafeAreaInsets = insets
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1000, height: 700))
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        controller.view.layoutIfNeeded()
        return frame
    }
}
#endif
