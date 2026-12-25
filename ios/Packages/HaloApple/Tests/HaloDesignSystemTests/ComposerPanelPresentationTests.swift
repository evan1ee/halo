import Testing
@testable import HaloDesignSystem

@Suite("ComposerPanelPresentation")
struct ComposerPanelPresentationTests {
    @Test("Mac always uses anchored popovers")
    func macAlwaysPopover() {
        #expect(ComposerPanelPresentation.style(regularWidth: false, keyboardOverlap: 300, isMac: true) == .popover)
        #expect(ComposerPanelPresentation.style(regularWidth: true, keyboardOverlap: 0, isMac: true) == .popover)
    }

    @Test("Regular width uses popover without docked software keyboard and drawer with one")
    func regularWidthFollowsKeyboard() {
        #expect(ComposerPanelPresentation.style(regularWidth: true, keyboardOverlap: 0, isMac: false) == .popover)
        #expect(ComposerPanelPresentation.style(regularWidth: true, keyboardOverlap: 290, isMac: false) == .drawer)
    }

    @Test("Compact width always uses docked drawer")
    func compactWidthAlwaysDrawer() {
        #expect(ComposerPanelPresentation.style(regularWidth: false, keyboardOverlap: 0, isMac: false) == .drawer)
        #expect(ComposerPanelPresentation.style(regularWidth: false, keyboardOverlap: 310, isMac: false) == .drawer)
    }
}
