import Foundation
import HaloFoundation

/// Every interactive object in a loaded timeline and its current state.
/// A pure function of the snapshot, recomputed on each change: it never holds state that could go stale.
public struct InteractiveTimelineState: Sendable, Equatable {
    public enum Object: Sendable, Equatable {
        case dice(DiceModule.Roll)
        case effect(EffectModule.Root)
        case list(ListModule.State)
        case ledger(LedgerModule.State)
        case wheel(WheelModule.State)
        case card(CardModule.State)
        /// A Coin transfer notice: only a notification; the card checks it against the verified ledger.
        case coinTransfer(CoinTransferModule.Notice)
        /// Render the fallback text: a kind this version doesn't know, a newer major version, or invalid data.
        case fallback(FallbackReason)
    }

    public enum FallbackReason: Sendable, Equatable {
        case unknownKind
        /// Halo should be updated to show it.
        case newerVersion
        case invalid
        /// Nobody can tell that its sender sent it (`EventOrigin.unproven`).
        case unproven
    }

    /// Root event ID → object.
    public private(set) var objects: [EventID: Object] = [:]
    /// Events that are operations: their timeline items have no row. Notify-updates are messages and keep theirs.
    public private(set) var hiddenEventIDs: Set<EventID> = []

    public init() {}

    /// `events` are the interactive events of the loaded items, in any order; redacted ones flagged.
    public init(_ events: [InteractiveEvent]) {
        var operationsByRoot: [EventID: [InteractiveEvent]] = [:]
        for event in events where event.envelope.role != .root {
            if event.envelope.role == .update { hiddenEventIDs.insert(event.eventID) }
            if let root = event.envelope.relatesTo { operationsByRoot[root, default: []].append(event) }
        }
        for root in events where root.envelope.role == .root && !root.isRedacted {
            objects[root.eventID] = Self.object(for: root, in: operationsByRoot[root.eventID] ?? [])
        }
    }

    public subscript(root: EventID) -> Object? { objects[root] }

    private static let supportedVersions: [InteractiveKind: Int] = [
        DiceModule.kind: DiceModule.version, EffectModule.kind: EffectModule.version,
        ListModule.kind: ListModule.version, LedgerModule.kind: LedgerModule.version,
        WheelModule.kind: WheelModule.version,
        CardModule.kind: CardModule.version, CoinTransferModule.kind: CoinTransferModule.version,
    ]

    /// The object of an unconfirmed local root (still sending, so no event ID and no operations yet).
    /// Returns `nil` for non-roots or kinds whose cards require a server-assigned event ID.
    public static func pendingObject(for envelope: InteractiveEnvelope) -> Object? {
        guard envelope.role == .root else { return nil }
        guard let supported = supportedVersions[envelope.kind] else { return .fallback(.unknownKind) }
        guard envelope.version <= supported else { return .fallback(.newerVersion) }
        switch envelope.kind {
        case DiceModule.kind:
            return DiceModule.decode(envelope).map(Object.dice) ?? .fallback(.invalid)
        case EffectModule.kind:
            return EffectModule.decode(envelope).map(Object.effect) ?? .fallback(.invalid)
        default:
            return nil
        }
    }

    static func object(for root: InteractiveEvent, in events: [InteractiveEvent]) -> Object {
        let envelope = root.envelope
        guard let supported = supportedVersions[envelope.kind] else { return .fallback(.unknownKind) }
        guard envelope.version <= supported else { return .fallback(.newerVersion) }
        guard root.origin.counts || !InteractiveReducer.provenKinds.contains(envelope.kind) else { return .fallback(.unproven) }
        switch envelope.kind {
        case DiceModule.kind:
            return DiceModule.decode(envelope).map(Object.dice) ?? .fallback(.invalid)
        case EffectModule.kind:
            return EffectModule.decode(envelope).map(Object.effect) ?? .fallback(.invalid)
        case ListModule.kind:
            guard let list = ListModule.decodeRoot(envelope) else { return .fallback(.invalid) }
            let operations = InteractiveReducer.operations(for: root, in: events)
            return .list(ListModule.reduce(list, creator: root.sender, operations: operations))
        case LedgerModule.kind:
            guard let ledger = LedgerModule.decodeRoot(envelope) else { return .fallback(.invalid) }
            let operations = InteractiveReducer.operations(for: root, in: events)
            return .ledger(LedgerModule.reduce(ledger, creator: root.sender, operations: operations))
        case WheelModule.kind:
            guard let wheel = WheelModule.decodeRoot(envelope) else { return .fallback(.invalid) }
            let operations = InteractiveReducer.operations(for: root, in: events)
            return .wheel(WheelModule.reduce(wheel, wheel: root.eventID, creator: root.sender, operations: operations))
        case CardModule.kind:
            return CardModule.state(of: root, in: events).map(Object.card) ?? .fallback(.invalid)
        case CoinTransferModule.kind:
            return CoinTransferModule.decode(envelope).map(Object.coinTransfer) ?? .fallback(.invalid)
        default:
            return .fallback(.unknownKind)
        }
    }
}
