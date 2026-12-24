import Foundation
import HaloFoundation

/// Halo Coin protocol constants (docs/ARCHITECTURE_RATIONALE.md, ADR-0032). Pure; works on Linux.
public enum CoinProtocol {
    public static let version: Int64 = 1
    public static let relationKey = "m.relates_to"
    /// Content larger than this, canonically encoded, is invalid.
    public static let maximumContentBytes = 32_768
    /// Accounts a checkpoint may list.
    public static let maximumCheckpointAccounts = 500
    public static let maximumTextLength = 200
    public static let maximumNameLength = 64
    /// 2^53 − 1: the largest amount, supply, cap or balance.
    public static let maximumAmount = CanonicalJSON.maximumInteger
}

/// The four event types. All are message-like events, never state.
public enum CoinEventType: String, Sendable, CaseIterable {
    case config = "one.mbm.halo.coin.config"
    case intent = "one.mbm.halo.coin.intent"
    case settlement = "one.mbm.halo.coin.settlement"
    case checkpoint = "one.mbm.halo.coin.checkpoint"

    /// Coin's own events (these four and the discovery marker) have no row in a chat: they are ledger
    /// data, read by the wallet. What a person sees of a transfer is its notice.
    public static func isProtocolEvent(_ type: String?) -> Bool {
        guard let type else { return false }
        return type.hasPrefix(CoinDiscoveryMarker.protocolID + ".")
    }
}

/// Who holds a balance: a Matrix user, or the ledger's own reserve, `"treasury"`.
public struct CoinAccount: Hashable, Sendable, Comparable, CustomStringConvertible {
    public static let treasuryName = "treasury"
    public static let treasury = CoinAccount(raw: treasuryName)

    public let rawValue: String

    private init(raw: String) { rawValue = raw }

    public init(_ user: UserID) { rawValue = user.rawValue }

    /// `"treasury"` or a valid user ID; nil otherwise.
    public init?(wire: String) {
        if wire == Self.treasuryName { rawValue = wire } else if let user = try? UserID(wire) { rawValue = user.rawValue } else { return nil }
    }

    public var user: UserID? { rawValue == Self.treasuryName ? nil : try? UserID(rawValue) }
    public var isTreasury: Bool { rawValue == Self.treasuryName }
    public static func < (lhs: CoinAccount, rhs: CoinAccount) -> Bool { Array(lhs.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.rawValue.utf8)) }
    public var description: String { isTreasury ? "CoinAccount(treasury)" : "CoinAccount(<redacted>)" }
}

/// The device pinned as coordinator for an epoch.
public struct CoinCoordinator: Hashable, Sendable {
    public let user: UserID
    public let device: DeviceID
    public init(user: UserID, device: DeviceID) { self.user = user; self.device = device }
}

public struct CoinCurrency: Hashable, Sendable {
    /// 1–12 of `A-Z 0-9`; display only.
    public let code: String
    public let name: String
    /// 0–6; display only.
    public let decimals: Int
    public init(code: String, name: String, decimals: Int) { self.code = code; self.name = name; self.decimals = decimals }
}

/// One event of a ledger as the adapter read it (decrypted by the SDK). The reducer trusts only these Matrix facts and the content.
public struct CoinEvent: Sendable, Hashable {
    public enum Payload: Sendable, Hashable {
        /// The decrypted `content` object (the original content when the event was edited: edits never count).
        case content(CanonicalJSON.Value)
        /// Redacted: content gone; `type` and `sender` are still known.
        case redacted
        /// Not decrypted (no key yet): only the cleartext sender and relation are known.
        case undecryptable
    }

    public let eventID: EventID
    public let room: RoomID
    public let sender: UserID
    /// The sending device from the decryption (`EventEncryptionInfo.senderDeviceId`); nil when unknown.
    public let senderDevice: DeviceID?
    /// `origin_server_ts`, milliseconds: used only for intent expiry and display order.
    public let timestamp: Int64
    /// The event type; nil when the event couldn't be decrypted.
    public let type: String?
    /// The `m.reference` target as the server saw it (cleartext in encrypted rooms); nil for the genesis.
    public let relatesTo: EventID?
    public let payload: Payload
    /// Whether the sending device is known to be `sender`'s: signed by their identity, with no identity change this person hasn't
    /// accepted. Being encrypted isn't enough: anyone with the account's password can add a device, and the server can swap an identity.
    public let isProven: Bool

    public init(eventID: EventID, room: RoomID, sender: UserID, senderDevice: DeviceID?, timestamp: Int64, type: String?,
                relatesTo: EventID?, payload: Payload, isProven: Bool = true) {
        self.eventID = eventID
        self.room = room
        self.sender = sender
        self.senderDevice = senderDevice
        self.timestamp = timestamp
        self.type = type
        self.relatesTo = relatesTo
        self.payload = payload
        self.isProven = isProven
    }

    /// The same event from a sender whose identity changed and wasn't accepted yet.
    public func unproven() -> CoinEvent {
        CoinEvent(eventID: eventID, room: room, sender: sender, senderDevice: senderDevice, timestamp: timestamp, type: type,
                  relatesTo: relatesTo, payload: payload, isProven: false)
    }
}

/// How far a ledger can be trusted. Priority: frozen > degraded > incomplete > complete.
public enum CoinLedgerStatus: String, Sendable, Comparable, CaseIterable {
    case complete
    /// Set by the application while events are still being read; the reducer never returns it.
    case rebuilding
    case incomplete
    /// A ledger only a discovery marker tells of: its genesis can't be decrypted here. Set by
    /// `CoinDeclaredLedger`, never by the reducer; no state, balance or action comes with it. Shown like `incomplete`.
    /// (A ledger no consistent marker declares and no genesis reads is not discovered at all: there is no value for it.)
    case declaredUnreadable
    case degraded
    case frozen

    private var rank: Int {
        switch self {
        case .complete: 0
        case .rebuilding: 1
        case .incomplete: 2
        case .declaredUnreadable: 3
        case .degraded: 4
        case .frozen: 5
        }
    }

    public static func < (lhs: CoinLedgerStatus, rhs: CoinLedgerStatus) -> Bool { lhs.rank < rhs.rank }
}

/// Why an event didn't count, or what it says about the ledger. Kept for diagnostics and tests; never content.
public enum CoinIssueReason: String, Sendable, Hashable, Comparable {
    case malformed, edited, wrongRoom, unauthorized, wrongEpoch, wrongSequence
    /// An entry from a known author whose predecessor this device doesn't hold: a gap.
    case unknownPredecessor
    /// An entry from a known author built on an entry that wasn't valid.
    case invalidPredecessor
    case insufficientBalance, overflow, capExceeded
    case intentMissing, intentMismatch, intentConsumed, intentExpired, intentRedacted
    case redacted, undecryptable, checkpointMismatch, fork, abandoned, duplicate
    /// An entry from the coordinator user whose sending device this device can't tell (decrypted with a key shared on invite
    /// or forwarded, or read without encryption info): it can't be checked, so the walk stops there and the ledger is
    /// `incomplete`, never `complete` without it.
    case unknownDevice
    /// An entry or a request in the name of someone who may send it, but not proven to come from them (`CoinEvent.isProven`). It may be
    /// real, so an entry isn't skipped; it may be forged, so it changes nothing. A proven entry in the same place beats it.
    case unprovenSender

    public static func < (lhs: CoinIssueReason, rhs: CoinIssueReason) -> Bool { lhs.rawValue < rhs.rawValue }
}

public struct CoinIssue: Sendable, Hashable, Comparable {
    public let eventID: EventID
    public let reason: CoinIssueReason
    public init(eventID: EventID, reason: CoinIssueReason) { self.eventID = eventID; self.reason = reason }

    public static func < (lhs: CoinIssue, rhs: CoinIssue) -> Bool {
        if lhs.eventID != rhs.eventID { return Array(lhs.eventID.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.eventID.rawValue.utf8)) }
        return lhs.reason < rhs.reason
    }
}

public struct CoinChainPosition: Sendable, Hashable {
    public let seq: Int64
    public let hash: String
    public let eventID: EventID
    public init(seq: Int64, hash: String, eventID: EventID) { self.seq = seq; self.hash = hash; self.eventID = eventID }
}

/// One applied chain entry, for history views.
public struct CoinAppliedEntry: Sendable, Hashable {
    public let position: CoinChainPosition
    public let type: CoinEventType
    public let op: String
    public let sender: UserID
    public let timestamp: Int64
    /// The verified operation; what a transfer notice is built from and checked against.
    public let operation: CoinWire.Operation?
    public init(position: CoinChainPosition, type: CoinEventType, op: String, sender: UserID, timestamp: Int64,
                operation: CoinWire.Operation? = nil) {
        self.position = position
        self.type = type
        self.op = op
        self.sender = sender
        self.timestamp = timestamp
        self.operation = operation
    }
}

/// What every Halo client derives from a ledger's events.
public struct CoinLedgerState: Sendable, Equatable {
    /// = currency ID = the genesis event ID.
    public let ledgerID: EventID
    public let room: RoomID
    public let issuer: UserID
    public internal(set) var currency: CoinCurrency
    public internal(set) var supplyCap: Int64?
    public internal(set) var coordinator: CoinCoordinator
    public internal(set) var epoch: Int64
    /// The last verified entry (the genesis when nothing else is).
    public internal(set) var head: CoinChainPosition
    public internal(set) var supply: Int64
    /// Non-zero balances only.
    public internal(set) var balances: [CoinAccount: Int64]
    public internal(set) var status: CoinLedgerStatus
    /// Sorted by event ID, then reason.
    public internal(set) var issues: [CoinIssue]
    /// The verified chain after the genesis, in order.
    public internal(set) var history: [CoinAppliedEntry]
    /// Valid intents not consumed on the verified chain, by `(origin_server_ts, event_id)`.
    public internal(set) var pendingIntents: [EventID]
    /// Where the ledger forked, when frozen.
    public internal(set) var forkPoint: CoinChainPosition?

    /// Nothing but unproven entries keeps this ledger from being complete. The coordinator may then write the next entry,
    /// which beats them; otherwise one forged event would stop the ledger for good.
    public internal(set) var isHeldByUnprovenOnly: Bool = false

    public func balance(of account: CoinAccount) -> Int64 { balances[account] ?? 0 }
}
