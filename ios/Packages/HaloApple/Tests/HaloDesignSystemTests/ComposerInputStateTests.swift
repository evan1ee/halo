import Testing
@testable import HaloDesignSystem

@Suite("ComposerInputState")
struct ComposerInputStateTests {
    @Test("tapping the field shows the keyboard; losing focus ends it")
    func keyboard() {
        var state = ComposerInputState()
        state.fieldFocused()
        #expect(state.mode == .keyboard && state.wantsFieldFocus)
        state.fieldUnfocused()
        #expect(state.mode == .idle && !state.wantsFieldFocus)
    }

    @Test("a panel toggle opens the panel, a second tap swaps it back for the keyboard")
    func toggle() {
        var state = ComposerInputState(mode: .keyboard)
        state.toggle(.expression)
        #expect(state.panel == .expression && !state.wantsFieldFocus && state.showsKeyboardToggle(for: .expression))
        // The field losing focus because the panel opened must not close the panel.
        state.fieldUnfocused()
        #expect(state.panel == .expression)
        state.toggle(.expression)
        #expect(state.mode == .keyboard && state.lingeringPanel == .expression && state.displayedPanel == .expression)
        state.keyboardCoversLingeringPanel()
        #expect(state.displayedPanel == nil)
    }

    @Test("switching between panels replaces the open one directly")
    func switchPanels() {
        var state = ComposerInputState(mode: .panel(.attachments))
        state.toggle(.expression)
        #expect(state.panel == .expression && state.lingeringPanel == nil)
    }

    @Test("a keyboard raised inside an open panel is the panel's search; hiding it restores the panel")
    func panelSearch() {
        var state = ComposerInputState(mode: .panel(.expression))
        state.keyboardWillShow()
        #expect(state.panelSearching && state.panel == .expression)
        state.keyboardWillHide()
        #expect(!state.panelSearching && state.panel == .expression)
    }

    @Test("the on-screen keyboard hiding while the field keeps focus (a hardware keyboard's first key) keeps keyboard mode")
    func keyboardHidesFieldKeepsFocus() {
        var state = ComposerInputState(mode: .keyboard)
        state.keyboardWillShow()
        #expect(!state.panelSearching)
        state.keyboardWillHide()
        #expect(state.mode == .keyboard && state.wantsFieldFocus)
        state.fieldUnfocused()  // the field letting go is what ends keyboard mode
        #expect(state.mode == .idle)
    }

    @Test("dismiss closes everything")
    func dismiss() {
        var state = ComposerInputState(mode: .panel(.attachments))
        state.keyboardWillShow()
        state.dismiss()
        #expect(state == ComposerInputState())
    }

    @Test("panel height follows the docked keyboard within bounds; hardware keyboard bars don't shrink it")
    func panelHeight() {
        #expect(ComposerPanelMetrics.panelHeight(lastKeyboardOverlap: nil) == ComposerPanelMetrics.minimumHeight)
        #expect(ComposerPanelMetrics.panelHeight(lastKeyboardOverlap: 302) == 302)
        #expect(ComposerPanelMetrics.panelHeight(lastKeyboardOverlap: 55) == ComposerPanelMetrics.minimumHeight)
        #expect(ComposerPanelMetrics.panelHeight(lastKeyboardOverlap: 900) == ComposerPanelMetrics.maximumHeight)
    }

    @Test("the area under the composer stays the same height while the keyboard and a panel swap, in both directions")
    func handOver() {
        let height = 300.0
        // Keyboard → panel: the keyboard animates out over the panel; the area keeps the panel's height.
        let opening = ComposerInputState(mode: .panel(.expression))
        for overlap in stride(from: 300.0, through: 0, by: -50) {
            #expect(ComposerPanelMetrics.areaHeight(state: opening, panelHeight: height, keyboardOverlap: overlap) == height)
        }
        // Panel → keyboard: the replaced panel lingers under the rising keyboard; still the same height.
        var closing = ComposerInputState(mode: .panel(.expression))
        closing.fieldFocused()
        for overlap in stride(from: 0.0, through: 300, by: 50) {
            #expect(ComposerPanelMetrics.areaHeight(state: closing, panelHeight: height, keyboardOverlap: overlap) == height)
        }
        closing.keyboardCoversLingeringPanel()
        #expect(ComposerPanelMetrics.areaHeight(state: closing, panelHeight: height, keyboardOverlap: 300) == 300)
        // The keyboard alone: its own height; idle: nothing.
        #expect(ComposerPanelMetrics.areaHeight(state: ComposerInputState(mode: .keyboard), panelHeight: height, keyboardOverlap: 291) == 291)
        #expect(ComposerPanelMetrics.areaHeight(state: ComposerInputState(), panelHeight: height, keyboardOverlap: 0) == 0)
        // A search field inside the panel: the keyboard plus the panel's search strip above it.
        var searching = ComposerInputState(mode: .panel(.expression))
        searching.keyboardWillShow()
        #expect(ComposerPanelMetrics.areaHeight(state: searching, panelHeight: height, keyboardOverlap: 300) == 300 + ComposerPanelMetrics.searchHeight)
    }

    @Test("↑ pulls an open panel up to the tall height, ↓ brings it back; nothing without a panel; leaving the panel resets it")
    func expand() {
        var state = ComposerInputState()
        state.toggleExpanded()
        #expect(!state.panelExpanded)
        state.open(.expression)
        state.toggleExpanded()
        #expect(state.panelExpanded)
        #expect(ComposerPanelMetrics.areaHeight(state: state, panelHeight: 300, expandedHeight: 640, keyboardOverlap: 0) == 640)
        state.toggleExpanded()
        #expect(ComposerPanelMetrics.areaHeight(state: state, panelHeight: 300, expandedHeight: 640, keyboardOverlap: 0) == 300)
        state.toggleExpanded()
        state.fieldFocused()
        #expect(!state.panelExpanded)
        state.open(.attachments)
        state.toggleExpanded()
        state.dismiss()
        #expect(!state.panelExpanded)
    }

    @Test("the tall height leaves room for the navigation bar and composer, never below the normal panel")
    func expandedHeight() {
        #expect(ComposerPanelMetrics.expandedHeight(windowHeight: 878, topInset: 62, panelHeight: 300) == 666)
        #expect(ComposerPanelMetrics.expandedHeight(windowHeight: 400, topInset: 20, panelHeight: 300) == 300)
    }

    @Test("the first panel's height estimate matches the keyboards measured on each iPhone size within a point", arguments: [
        (375.0, 812.0, 34.0, 303.0),  // iPhone 13 mini
        (390, 844, 34, 294),  // iPhone 17e
        (393, 852, 34, 294.1),  // iPhone 16
        (402, 874, 34, 294),  // iPhone 17
        (420, 912, 34, 312.3),  // iPhone Air
        (430, 932, 34, 313),  // iPhone 16 Plus
        (440, 956, 34, 313),  // iPhone 18 Pro Max
        (375, 667, 0, 261)  // iPhone SE
    ])
    func keyboardEstimate(width: Double, height: Double, inset: Double, measured: Double) {
        #expect(abs(ComposerPanelMetrics.estimatedKeyboardOverlap(windowWidth: width, windowHeight: height, bottomInset: inset) - measured) < 1)
    }

    @Test("no estimate without a window")
    func keyboardEstimateWithoutWindow() {
        #expect(ComposerPanelMetrics.estimatedKeyboardOverlap(windowWidth: 0, windowHeight: 0, bottomInset: 0) == 0)
    }
}

@Suite("ComposerInputController")
@MainActor
struct ComposerInputControllerTests {
    @Test("keyboard changes size the panels and drive the state")
    func keyboardEvents() {
        let controller = ComposerInputController()
        controller.fieldFocusChanged(true)
        controller.apply(isHiding: false, overlap: 291, duration: 0.25)
        #expect(controller.lastKeyboardOverlap == 291 && controller.panelHeight == 291)
        #expect(controller.areaHeight == 291)  // the keyboard's height
        controller.toggle(.expression)
        #expect(controller.areaHeight == 291)  // the panel under the leaving keyboard: same height
        controller.apply(isHiding: true, overlap: 0, duration: 0.25)
        #expect(controller.areaHeight == 291 && controller.state.panel == .expression)
        // A hardware keyboard's bar while searching doesn't resize the panels.
        controller.apply(isHiding: false, overlap: 55, duration: 0.25)
        #expect(controller.state.panelSearching && controller.panelHeight == 291)
        controller.dismiss()
        #expect(controller.state.mode == .idle)
    }

    @Test("an open sheet's keyboard leaves the conversation alone; the one that comes back while the sheet closes makes room for itself")
    func keyboardUnderASheet() {
        let controller = ComposerInputController()
        controller.fieldFocusChanged(true)
        let shown = ComposerInputController.KeyboardChange(isHiding: false, overlap: 294, duration: 0.25)
        let hidden = ComposerInputController.KeyboardChange(isHiding: true, overlap: 0, duration: 0.25)
        controller.keyboardChanged(shown, under: .none)
        #expect(controller.areaHeight == 294)
        controller.keyboardChanged(hidden, under: .open)  // the sheet took the keyboard away
        #expect(controller.areaHeight == 0)
        controller.keyboardChanged(shown, under: .open)  // a field in the sheet
        #expect(controller.areaHeight == 0)
        controller.keyboardChanged(hidden, under: .open)
        controller.keyboardChanged(shown, under: .closing)
        #expect(controller.areaHeight == 294)
    }

    @Test("the field taking focus back right after a panel opens keeps the panel; a later tap on the field swaps")
    func refocusRightAfterOpening() async throws {
        let controller = ComposerInputController()
        controller.fieldFocusChanged(true)
        controller.toggle(.expression)
        controller.fieldFocusChanged(false)
        controller.fieldFocusChanged(true)  // focus bouncing back in the same moment
        #expect(controller.state.panel == .expression)
        try await Task.sleep(for: ComposerInputController.refocusGuard + .milliseconds(100))
        controller.fieldFocusChanged(true)  // the user taps the field
        #expect(controller.state.mode == .keyboard && controller.state.lingeringPanel == .expression)
    }
}
