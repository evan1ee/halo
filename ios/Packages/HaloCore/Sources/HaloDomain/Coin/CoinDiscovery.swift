import Foundation
import HaloFoundation

/// The ledger discovery marker: a cleartext room state event that says only that a Coin ledger was
/// declared in the room, so a member who can't decrypt the genesis sees the ledger as `incomplete` instead of not at all. It
/// proves nothing else: not that the ledger is valid, complete or what any balance is, and it is not a coordinator signature.
/// Its content is exactly `{"protocol", "v", "ledger"}`; the state key is the ledger ID, which is also the creation reference
/// (the genesis event ID).
public struct CoinDiscoveryMarker: Sendable, Hashable {
    public static let eventType = "one.mbm.halo.coin.ledger"
    public static let protocolID = "one.mbm.halo.coin"
    public static let version: Int64 = 1

    public let room: RoomID
    /// The genesis event ID.
    public let ledgerID: EventID
    /// Who declared it (the state event's sender).
    public let sender: UserID

    public init(room: RoomID, ledgerID: EventID, sender: UserID) {
        self.room = room
        self.ledgerID = ledgerID
        self.sender = sender
    }

    /// The content to send, canonical JSON: nothing but the three keys.
    public static func contentJSON(ledger: EventID) -> Data {
        CanonicalJSON.encode(.object(["protocol": .string(protocolID), "v": .integer(version), "ledger": .string(ledger.rawValue)]))
    }

    /// Why a marker isn't used. Every one of these means: no ledger is shown from the marker.
    public enum Problem: String, Error, Sendable, Hashable {
        /// Not a JSON object, a key missing or of the wrong type, or a key besides the three.
        case malformed
        case wrongProtocol, unsupportedVersion
        /// The state key isn't the `ledger` it names.
        case keyMismatch
        /// The server has no such event in the room.
        case genesisMissing
        /// The event it names was sent by someone else than the marker.
        case senderMismatch
        /// The event it names isn't encrypted: a Coin genesis always is.
        case notEncrypted
        /// The event it names was redacted: there is no genesis any more.
        case genesisRedacted
        /// The event it names can't be a genesis: it relates to another event (a genesis has no relation), is a
        /// state event, or isn't the event asked for.
        case notGenesis
    }

    /// Parses a marker state event. Strict: anything else in the content makes it `malformed`.
    public static func parse(room: RoomID, stateKey: String, sender: UserID, contentJSON: Data) -> Result<CoinDiscoveryMarker, Problem> {
        guard case .object(let object)? = try? CanonicalJSON.parse(contentJSON), Set(object.keys) == ["protocol", "v", "ledger"],
              case .string(let protocolID)? = object["protocol"], case .integer(let version)? = object["v"],
              case .string(let ledgerText)? = object["ledger"], let ledger = try? EventID(ledgerText)
        else { return .failure(.malformed) }
        guard protocolID == Self.protocolID else { return .failure(.wrongProtocol) }
        guard version == Self.version else { return .failure(.unsupportedVersion) }
        guard stateKey == ledger.rawValue else { return .failure(.keyMismatch) }
        return .success(CoinDiscoveryMarker(room: room, ledgerID: ledger, sender: sender))
    }
}

/// What the server and the SDK tell about the event a marker names, without its content: its sender, whether it went over the
/// wire encrypted, whether it was redacted, whether it has the shape of a genesis (the event asked for, not state, no cleartext
/// `m.relates_to`), and whether this device decrypted it.
public struct CoinGenesisEnvelope: Sendable, Hashable {
    public let sender: UserID
    public let isEncrypted: Bool
    public let isDecrypted: Bool
    public let isRedacted: Bool
    public let isGenesisShaped: Bool

    public init(sender: UserID, isEncrypted: Bool, isDecrypted: Bool, isRedacted: Bool = false, isGenesisShaped: Bool = true) {
        self.sender = sender
        self.isEncrypted = isEncrypted
        self.isDecrypted = isDecrypted
        self.isRedacted = isRedacted
        self.isGenesisShaped = isGenesisShaped
    }
}

/// One marker as read from a room's state, with the envelope of the event it names (nil when the server has none).
public struct CoinMarkerRead: Sendable, Hashable {
    public let room: RoomID
    public let stateKey: String
    public let sender: UserID
    public let contentJSON: Data
    public let genesis: CoinGenesisEnvelope?

    public init(room: RoomID, stateKey: String, sender: UserID, contentJSON: Data, genesis: CoinGenesisEnvelope?) {
        self.room = room
        self.stateKey = stateKey
        self.sender = sender
        self.contentJSON = contentJSON
        self.genesis = genesis
    }
}

/// A ledger a trustworthy marker declares whose genesis this device can't decrypt. Always `incomplete`; it has no currency,
/// coordinator or balance, so nothing can be shown or decided from it (no zero balance, no transfer, no settlement).
public struct CoinDeclaredLedger: Sendable, Hashable, Identifiable {
    public let marker: CoinDiscoveryMarker
    public var id: EventID { marker.ledgerID }
    public var room: RoomID { marker.room }
    public var issuer: UserID { marker.sender }
    public var status: CoinLedgerStatus { .declaredUnreadable }
}

/// Turns marker reads into declared ledgers.
public enum CoinDiscovery {
    /// The marker, when it is well formed and consistent with the event it names; otherwise why not.
    public static func check(_ read: CoinMarkerRead) -> Result<CoinDiscoveryMarker, CoinDiscoveryMarker.Problem> {
        let parsed = CoinDiscoveryMarker.parse(room: read.room, stateKey: read.stateKey, sender: read.sender, contentJSON: read.contentJSON)
        guard case .success(let marker) = parsed else { return parsed }
        guard let genesis = read.genesis else { return .failure(.genesisMissing) }
        guard genesis.sender == marker.sender else { return .failure(.senderMismatch) }
        guard genesis.isEncrypted else { return .failure(.notEncrypted) }
        guard !genesis.isRedacted else { return .failure(.genesisRedacted) }
        guard genesis.isGenesisShaped else { return .failure(.notGenesis) }
        return .success(marker)
    }

    /// The ledgers to show as `incomplete` from their markers: consistent markers whose genesis this device can't decrypt, or whose
    /// sender isn't proven (`unproven`), and that aren't already read from their genesis. A decrypted genesis decides by itself: a valid one is a ledger, anything else
    /// (another kind of message) is nothing, whatever the marker says.
    public static func declared(_ reads: [CoinMarkerRead], readable: Set<EventID>, unproven: Set<EventID> = []) -> [CoinDeclaredLedger] {
        var seen: Set<EventID> = []
        return reads.compactMap { read in
            guard case .success(let marker) = check(read), read.genesis?.isDecrypted == false || unproven.contains(marker.ledgerID), !readable.contains(marker.ledgerID),
                  seen.insert(marker.ledgerID).inserted else { return nil }
            return CoinDeclaredLedger(marker: marker)
        }
        .sorted { ($0.room.rawValue, $0.id.rawValue) < ($1.room.rawValue, $1.id.rawValue) }
    }
}
