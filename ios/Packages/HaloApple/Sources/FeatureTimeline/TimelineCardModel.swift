import Foundation
import HaloApplication
import HaloCardRendering
import HaloDomain
import HaloFoundation
import Observation

/// Halo Cards in the open room (ADR-0030, CARDS FR-C4): sends the step a person taps on a card in the chat through
/// `CardCoordinator`, and shows it as sending or failed until the room delivers it. What a person may do comes from the card's
/// state (`CardActionPlan`), never from here; the coordinator checks it again before anything is sent.
@MainActor @Observable
public final class TimelineCardModel {
    /// Sends and tracks steps; `nil` without a signed-in account's index (cards then still show, without buttons that send).
    public var coordinator: CardCoordinator?
    /// The signed-in person.
    public var me: UserID?
    /// Opens the Card Collection (the app's route); `nil` hides "View in Collection".
    @ObservationIgnored public var openCollection: (@MainActor () -> Void)?
    /// Own steps going out or failed, by card.
    public private(set) var progress: [EventID: CardStepProgress] = [:]

    private(set) var room: RoomID?
    private var attempts: [EventID: Attempt] = [:]

    private struct Attempt {
        let op: CardModule.Op
        let note: String?
        let state: CardModule.State
    }

    public init() {}

    /// The room the cards of this timeline are in.
    public func attach(room: RoomID) { self.room = room }

    var hasPendingSteps: Bool { !progress.isEmpty }
    public var canSend: Bool { coordinator != nil && me != nil && room != nil }

    /// Sends `op` on the card `state`. It returns once the step is queued; the card changes when the room delivers the step.
    public func perform(_ op: CardModule.Op, note: String?, on state: CardModule.State) async {
        guard let coordinator, let me, let room else { return }
        let root = state.rootEventID
        attempts[root] = Attempt(op: op, note: note, state: state)
        progress[root] = .sending(op)
        do {
            try await coordinator.perform(op, on: state, in: room, as: me, note: note)
        } catch {
            progress[root] = .failed(op, message: HaloErrorCopy.message(for: error, during: .sendInteractive))
            return
        }
        await refresh(root)
    }

    /// Sends the step of `root` that failed, again.
    public func retry(_ root: EventID) async {
        guard let attempt = attempts[root] else { return }
        await perform(attempt.op, note: attempt.note, on: attempt.state)
    }

    /// Forgets steps whose events are in this snapshot (by `op_id`).
    func reconcile(_ events: [InteractiveEvent]) {
        guard let coordinator else { return }
        let roots = Array(progress.keys)
        Task {
            await coordinator.reconcile(with: events)
            for root in roots { await refresh(root) }
        }
    }

    private func refresh(_ root: EventID) async {
        guard let coordinator else { return }
        if let pending = await coordinator.pendingStep(for: root) {
            if let failure = pending.failure {
                progress[root] = .failed(pending.op, message: HaloErrorCopy.message(for: failure, during: .sendInteractive))
            } else {
                progress[root] = .sending(pending.op)
            }
        } else {
            progress.removeValue(forKey: root)
            attempts.removeValue(forKey: root)
        }
    }
}
