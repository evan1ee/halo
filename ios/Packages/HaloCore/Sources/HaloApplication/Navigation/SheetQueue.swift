import Foundation

/// A sheet that waits its turn in a `SheetQueue`.
public protocol QueuedSheet: Identifiable {
    associatedtype Kind: Equatable
    /// What the sheet is for. Only one of a kind is shown or waiting; the newest one counts.
    var kind: Kind { get }
}

/// The sheets of one window, shown one after another. A sheet that opens by itself (What's New, the notifications explanation)
/// never takes the place of one the person is using.
public struct SheetQueue<Sheet: QueuedSheet> {
    /// The sheet on screen. The system sets it to `nil` when the person pulls the sheet down.
    public var current: Sheet?
    private var waiting: [Sheet] = []

    public init() {}

    /// Shows `sheet` now, or once the open one is closed.
    public mutating func present(_ sheet: Sheet) {
        waiting.removeAll { $0.kind == sheet.kind }
        if current == nil || current?.kind == sheet.kind {
            current = sheet
        } else {
            waiting.append(sheet)
        }
    }

    /// Closes the sheet of this kind, or forgets the one waiting. Another sheet stays.
    public mutating func close(_ kind: Sheet.Kind) {
        waiting.removeAll { $0.kind == kind }
        if current?.kind == kind { current = nil }
    }

    /// The sheet has left the screen: the next one follows, unless another one was opened meanwhile.
    public mutating func didDismiss() {
        guard current == nil, !waiting.isEmpty else { return }
        current = waiting.removeFirst()
    }
}
