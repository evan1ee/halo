#if canImport(UIKit)
@testable import HaloDesignSystem
import Testing
import UIKit

/// M21-8: landscape media on iPhone.
@Suite("Media orientation")
@MainActor
struct MediaOrientationTests {
    @Test("an iPhone turns only while a picture or video is up; an iPad always")
    func viewerCounted() {
        #expect(MediaOrientation.supported(for: .phone) == .portrait)
        #expect(MediaOrientation.supported(for: .pad) == .all)
        let viewer = MediaRotationController()
        viewer.viewIsAppearing(false)
        viewer.viewIsAppearing(false)  // counted once
        #expect(MediaOrientation.supported(for: .phone) == .allButUpsideDown)
        viewer.viewWillDisappear(false)
        viewer.viewWillDisappear(false)
        #expect(MediaOrientation.supported(for: .phone) == .portrait)
    }
}
#endif
