import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// Interactive messages in the open room (ADR-0028, M23-4): sending dice and effects through `InteractiveMessageCoordinator`,
/// and which effect plays over the timeline. An effect plays once, for an effect root that arrives **live** in the open room
/// (not from the first load or from older pages) and is under two minutes old; the view skips it with Reduce Motion
/// (ARCHITECTURE §7, IMQ-7).
@MainActor @Observable
public final class TimelineInteractiveModel {
    public struct PlayingEffect: Equatable, Sendable, Identifiable {
        public let id: EventID
        public let effect: EffectModule.Effect
    }

    /// The effect playing now, if any; the overlay calls `finished(_:)` when it is done.
    public private(set) var playing: PlayingEffect?
    /// Why the last send failed, for the panel to show.
    public internal(set) var sendError: String?
    /// Waiting to play after the current one, oldest first (at most `queueLimit`).
    private var queue: [PlayingEffect] = []
    private static let queueLimit = 3
    private static let liveWindow: TimeInterval = 120
    /// Effect events already played or passed over, for the life of the process: reopening a room never replays one.
    private static var handled: Set<EventID> = []

    let messages: InteractiveMessageCoordinator
    private let now: @Sendable () -> Date

    init(messages: InteractiveMessageCoordinator, now: @escaping @Sendable () -> Date) {
        self.messages = messages
        self.now = now
    }

    /// Looks at a live (not focused) snapshot's rows. `previousTail` is the row that was last in the previous snapshot of the
    /// landed room, `nil` while the room is still opening (everything then is history). Effects above it came from older pages.
    func update(rows: [TimelineRow], previousTail: String?) {
        var arrivedAfterTail = previousTail == nil
        for row in rows {
            if row.id == previousTail { arrivedAfterTail = true; continue }
            guard case .effect(let root) = row.interactive, let id = row.eventID, !Self.handled.contains(id) else { continue }
            Self.handled.insert(id)
            let isRecent = row.timestamp.map { now().timeIntervalSince($0) < Self.liveWindow } ?? false
            guard previousTail != nil, arrivedAfterTail, isRecent else { continue }
            enqueue(PlayingEffect(id: id, effect: root.effect))
        }
    }

    /// The reader tapped an effect's card: it plays again (not while it is already playing).
    public func replay(id: EventID, effect: EffectModule.Effect) {
        let again = PlayingEffect(id: id, effect: effect)
        guard playing != again, !queue.contains(again) else { return }
        enqueue(again)
    }

    /// The overlay finished (or skipped) `effect`; the next one, if any, starts.
    public func finished(_ effect: PlayingEffect) {
        guard playing == effect else { return }
        playing = queue.isEmpty ? nil : queue.removeFirst()
    }

    private func enqueue(_ effect: PlayingEffect) {
        if playing == nil { playing = effect } else if queue.count < Self.queueLimit { queue.append(effect) }
    }

    // MARK: Sending

    /// Rolls `count` dice with `sides` sides and sends the result; `false` with `sendError` set when it couldn't.
    public func rollDice(count: Int, sides: Int) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.rollDice(count: count, sides: sides) }
    }

    public func sendEffect(_ effect: EffectModule.Effect, text: String? = nil) async -> Bool {
        await send { () async throws(HaloError) in try await self.messages.sendEffect(effect, text: text) }
    }

    private func send(_ body: () async throws(HaloError) -> some Any) async -> Bool {
        sendError = nil
        do {
            _ = try await body()
            return true
        } catch {
            sendError = HaloErrorCopy.message(for: error, during: .sendInteractive)
            return false
        }
    }

    /// Forgets which effects were handled (tests only: the set lives for the process).
    static func resetHandledForTesting() { handled.removeAll() }
}
