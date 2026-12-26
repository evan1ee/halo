import Foundation
import HaloDomain
import Synchronization

/// An in-memory `TodayWidgetPort` that can act like a locked phone.
public final class FakeTodayWidgetPort: TodayWidgetPort {
    private struct State {
        var record: TodayWidgetRecord?
        var titles: TodayWidgetTitles?
        var isLocked = false
        var saves = 0
        var reloads = 0
    }

    private let state = Mutex(State())
    public init() {}

    public var recordSaves: Int { state.withLock { $0.saves } }
    public var reloads: Int { state.withLock { $0.reloads } }
    /// Titles in the store, also those a locked phone can't read.
    public var storedTitles: TodayWidgetTitles? { state.withLock { $0.titles } }
    public func setLocked(_ locked: Bool) { state.withLock { $0.isLocked = locked } }

    public func record() -> TodayWidgetRecord? { state.withLock { $0.record } }
    public func save(_ record: TodayWidgetRecord) {
        state.withLock {
            $0.record = record
            $0.saves += 1
        }
    }

    public func titles() -> TodayWidgetTitles? { state.withLock { $0.isLocked ? nil : $0.titles } }
    public func save(_ titles: TodayWidgetTitles) -> Bool {
        state.withLock {
            guard !$0.isLocked else { return false }
            $0.titles = titles
            return true
        }
    }

    public func removeTitles() { state.withLock { $0.titles = nil } }
    public func clear() {
        state.withLock {
            $0.record = nil
            $0.titles = nil
        }
    }

    public func reload() { state.withLock { $0.reloads += 1 } }
}
