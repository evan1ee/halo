import Foundation
import HaloApplication
import HaloCardRendering
import HaloDomain
import HaloFoundation
import Observation

/// One card of the collection opened on its own (CARDS FR-C2): the big card, what the person may do (sent into the card's room
/// without opening it), and the history.
@MainActor @Observable
public final class CardDetailViewModel {
    public private(set) var card: CollectedCard
    public private(set) var progress = CardStepProgress.idle

    private let coordinator: CardCoordinator
    private let me: UserID
    private let name: @MainActor (UserID) -> String
    private let now: @Sendable () -> Date
    private let onChanged: (@MainActor () -> Void)?
    private var lastAttempt: (op: CardModule.Op, note: String?)?

    public init(card: CollectedCard, coordinator: CardCoordinator, me: UserID, name: @escaping @MainActor (UserID) -> String,
                now: @escaping @Sendable () -> Date = { Date() }, onChanged: (@MainActor () -> Void)? = nil) {
        self.onChanged = onChanged
        self.card = card
        self.coordinator = coordinator
        self.me = me
        self.name = name
        self.now = now
    }

    private var nowMilliseconds: Int64 { Int64((now().timeIntervalSince1970 * 1000).rounded()) }

    public var face: CardFaceModel { CardFaceModel(state: card.state, at: nowMilliseconds) { [name] in name($0) } }
    public var plan: CardActionPlan { CardActionPlan(state: card.state, me: me, at: nowMilliseconds) { [name] in name($0) } }
    public func displayName(_ user: UserID) -> String { name(user) }

    /// Sends `op` into the card's room. It returns once the step is queued; the card changes when the room delivers the step.
    public func perform(_ op: CardModule.Op, note: String? = nil) async {
        lastAttempt = (op, note)
        progress = .sending(op)
        do {
            try await coordinator.perform(op, on: card.state, in: card.room, as: me, note: note)
        } catch {
            progress = .failed(op, message: HaloErrorCopy.message(for: error, during: .sendInteractive))
            return
        }
        await reload()
        onChanged?()
    }

    /// Sends the step that failed again.
    public func retry() async {
        guard let attempt = lastAttempt else { return }
        await perform(attempt.op, note: attempt.note)
    }

    /// Compares the card with the server once on opening (ADR-0030 resync): whatever the index missed is read, then the card is
    /// read again. Offline it stays as it is.
    public func verify() async {
        if await coordinator.resync([card], force: true) { await reload() }
    }

    /// Reads the card again (the index changed): the state, and whether an own step is still going out or failed.
    public func reload() async {
        if let fresh = try? await coordinator.card(room: card.room, root: card.id) { card = fresh }  // best-effort: the card on screen stays while the index can't be read
        if let pending = await coordinator.pendingStep(for: card.id) {
            if pending.failure != nil {
                progress = .failed(pending.op, message: HaloErrorCopy.message(for: pending.failure ?? .internal(code: "CARD"), during: .sendInteractive))
            } else {
                progress = .sending(pending.op)
            }
        } else {
            progress = .idle
        }
    }
}
