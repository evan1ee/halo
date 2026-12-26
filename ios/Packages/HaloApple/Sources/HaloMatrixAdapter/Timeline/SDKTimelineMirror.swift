import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Synchronization

/// The items of an SDK timeline, kept from its updates. `convert` runs in the callback, so no upstream type is kept.
final class SDKTimelineMirror<Element: Sendable>: TimelineListener, Sendable {
    private struct State {
        var items: [Element] = []
        var updates = 0
        var failure: HaloError?
    }

    private let convert: @Sendable (MatrixRustSDK.TimelineItem) -> Element
    private let sleep: @Sendable (Duration) async -> Void
    private let changed: @Sendable () -> Void
    private let state = Mutex(State())

    /// `changed` runs after each update, on the SDK's thread.
    init(sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }, changed: @escaping @Sendable () -> Void = {},
         convert: @escaping @Sendable (MatrixRustSDK.TimelineItem) -> Element) {
        self.convert = convert
        self.sleep = sleep
        self.changed = changed
    }

    func onUpdate(diff: [MatrixRustSDK.TimelineDiff]) {
        apply(diff.map { ListDiff($0, convert: convert) })
    }

    func apply(_ diffs: [ListDiff<Element>]) {
        state.withLock { state in
            for diff in diffs {
                if case .reset = diff { state.failure = nil }
                do { try ListReducer.apply(diff, to: &state.items) } catch { state.failure = ErrorMapper.map(error) }
            }
            state.updates += 1
        }
        changed()
    }

    var updates: Int { state.withLock { $0.updates } }

    /// Throws after an update that didn't fit, until the next reset: a list with a gap must not pass for a complete one.
    func items() throws(HaloError) -> [Element] {
        try state.withLock { state throws(HaloError) -> [Element] in
            if let failure = state.failure { throw failure }
            return state.items
        }
    }

    /// What `body` finds in the items as they are, even after an update that didn't fit.
    func peek<Result: Sendable>(_ body: ([Element]) -> Result) -> Result { body(state.withLock { $0.items }) }

    /// Updates arrive on another thread a moment after the call that caused them: waits up to `waitTicks` ms for one, then until
    /// 10 ms pass without another, at most `quietTicks` times.
    func settle(after count: Int, waitTicks: Int = 300, quietTicks: Int = 200) async {
        for _ in 0..<waitTicks where updates <= count { await sleep(.milliseconds(1)) }
        var last = updates
        for _ in 0..<quietTicks {
            await sleep(.milliseconds(10))
            let now = updates
            if now == last { return }
            last = now
        }
    }
}

extension ListDiff {
    init(_ diff: MatrixRustSDK.TimelineDiff, convert: (MatrixRustSDK.TimelineItem) -> Element) {
        self = switch diff {
        case .append(let values): .append(values.map(convert))
        case .clear: .clear
        case .pushFront(let value): .pushFront(convert(value))
        case .pushBack(let value): .pushBack(convert(value))
        case .popFront: .popFront
        case .popBack: .popBack
        case .insert(let index, let value): .insert(index: Int(index), convert(value))
        case .set(let index, let value): .set(index: Int(index), convert(value))
        case .remove(let index): .remove(index: Int(index))
        case .truncate(let length): .truncate(length: Int(length))
        case .reset(let values): .reset(values.map(convert))
        }
    }
}
