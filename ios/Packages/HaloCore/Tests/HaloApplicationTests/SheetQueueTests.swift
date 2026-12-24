import HaloApplication
import Testing

@Suite("SheetQueue")
struct SheetQueueTests {
    private struct Sheet: QueuedSheet, Equatable {
        enum Kind { case preview, accounts, whatsNew }
        let kind: Kind
        var id = 0
    }

    @Test("a sheet that opens by itself waits until the open one has left the screen")
    func waits() {
        var sheets = SheetQueue<Sheet>()
        sheets.present(Sheet(kind: .preview))
        sheets.present(Sheet(kind: .whatsNew))
        #expect(sheets.current?.kind == .preview)
        sheets.close(.preview)
        #expect(sheets.current == nil, "not before the first one is gone")
        sheets.didDismiss()
        #expect(sheets.current?.kind == .whatsNew)
        sheets.current = nil  // pulled down
        sheets.didDismiss()
        #expect(sheets.current == nil)
    }

    @Test("a newer sheet of the same kind replaces the one shown or waiting")
    func sameKind() {
        var sheets = SheetQueue<Sheet>()
        sheets.present(Sheet(kind: .preview, id: 1))
        sheets.present(Sheet(kind: .preview, id: 2))
        #expect(sheets.current?.id == 2)
        sheets.present(Sheet(kind: .whatsNew, id: 3))
        sheets.present(Sheet(kind: .whatsNew, id: 4))
        sheets.close(.preview)
        sheets.didDismiss()
        #expect(sheets.current?.id == 4)
        sheets.close(.whatsNew)
        sheets.didDismiss()
        #expect(sheets.current == nil)
    }

    @Test("closing one kind leaves another sheet open, and forgets one that waits")
    func closing() {
        var sheets = SheetQueue<Sheet>()
        sheets.present(Sheet(kind: .accounts))
        sheets.present(Sheet(kind: .preview))
        sheets.close(.preview)
        #expect(sheets.current?.kind == .accounts)
        sheets.close(.accounts)
        sheets.didDismiss()
        #expect(sheets.current == nil)
    }

    @Test("a sheet opened while another one is leaving is shown first, then the waiting one")
    func openedWhileLeaving() {
        var sheets = SheetQueue<Sheet>()
        sheets.present(Sheet(kind: .accounts))
        sheets.present(Sheet(kind: .whatsNew))
        sheets.close(.accounts)
        sheets.present(Sheet(kind: .preview))
        sheets.didDismiss()
        #expect(sheets.current?.kind == .preview)
        sheets.close(.preview)
        sheets.didDismiss()
        #expect(sheets.current?.kind == .whatsNew)
    }
}
