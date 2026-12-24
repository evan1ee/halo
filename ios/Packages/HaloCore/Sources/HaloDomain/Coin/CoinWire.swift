import Foundation
import HaloFoundation

/// Reads and writes the content of the four Coin event types. Decoding is strict about the fields it
/// uses and ignores unknown ones (they still count in the hash). Pure; works on Linux.
public enum CoinWire {
    public typealias Object = [String: CanonicalJSON.Value]

    // MARK: Models

    public struct Genesis: Sendable, Hashable {
        public let currency: CoinCurrency
        public let supplyCap: Int64?
        public let coordinator: CoinCoordinator
        public init(currency: CoinCurrency, supplyCap: Int64?, coordinator: CoinCoordinator) {
            self.currency = currency
            self.supplyCap = supplyCap
            self.coordinator = coordinator
        }
    }

    /// Why the coordinator refused an intent.
    public enum RejectReason: String, Sendable, Hashable, CaseIterable {
        case insufficientBalance = "insufficient_balance"
        case expired, invalid, declined
        case capExceeded = "cap_exceeded"
        /// The recipient wasn't a joined member when the coordinator settled; readers can't re-check it.
        case notMember = "not_member"
    }

    /// The operation of a chain entry.
    public enum Operation: Sendable, Hashable {
        case mint(to: CoinAccount, amount: Int64)
        case reward(to: UserID, amount: Int64, reason: String?)
        case systemTransfer(to: UserID, amount: Int64, reason: String?)
        case transfer(intent: EventID, from: UserID, to: UserID, amount: Int64)
        case burn(intent: EventID, from: UserID, amount: Int64)
        case reject(intent: EventID, reason: RejectReason)
        case update(name: String?, supplyCap: Int64?)
        case authority(CoinCoordinator)
        case takeover(CoinCoordinator, abandon: [String])
        case resolve(abandon: [String])
        case checkpoint(supply: Int64, balances: [CoinAccount: Int64])

        public var name: String {
            switch self {
            case .mint: "mint"
            case .reward: "reward"
            case .systemTransfer: "system_transfer"
            case .transfer: "transfer"
            case .burn: "burn"
            case .reject: "reject"
            case .update: "update"
            case .authority: "authority"
            case .takeover: "takeover"
            case .resolve: "resolve"
            case .checkpoint: "checkpoint"
            }
        }

        /// Whether the entry opens a new epoch: the ledger has another coordinator after it.
        public var startsEpoch: Bool {
            switch self {
            case .authority, .takeover: true
            default: false
            }
        }

        /// Only the epoch's coordinator device may write it; `takeover` and `resolve` are the issuer's, from any device.
        public var needsCoordinator: Bool {
            switch self {
            case .takeover, .resolve: false
            default: true
            }
        }

        /// The event type that carries this operation.
        public var eventType: CoinEventType {
            switch self {
            case .mint, .reward, .systemTransfer, .transfer, .burn, .reject: .settlement
            case .update, .authority, .takeover, .resolve: .config
            case .checkpoint: .checkpoint
            }
        }
    }

    public struct Entry: Sendable, Hashable {
        public let seq: Int64
        public let prev: String
        public let epoch: Int64
        public let operation: Operation
        public init(seq: Int64, prev: String, epoch: Int64, operation: Operation) {
            self.seq = seq
            self.prev = prev
            self.epoch = epoch
            self.operation = operation
        }
    }

    public enum Action: Sendable, Hashable {
        case transfer(to: UserID)
        case burn
    }

    public struct Intent: Sendable, Hashable {
        public let opID: String
        public let action: Action
        public let amount: Int64
        public let memo: String?
        /// Milliseconds since 1970; a settlement after this is invalid.
        public let expiresAt: Int64?
        public init(opID: String, action: Action, amount: Int64, memo: String? = nil, expiresAt: Int64? = nil) {
            self.opID = opID
            self.action = action
            self.amount = amount
            self.memo = memo
            self.expiresAt = expiresAt
        }
    }

    // MARK: Decoding

    /// The content object when it has `v` 1, fits the size limit and isn't an edit.
    static func checkedObject(_ value: CanonicalJSON.Value) -> Object? {
        guard let object = value.object, object["v"]?.integer == CoinProtocol.version,
              CanonicalJSON.encode(value).count <= CoinProtocol.maximumContentBytes
        else { return nil }
        return object
    }

    /// Whether the content is an edit (`m.replace`): edits never count.
    static func isEdit(_ value: CanonicalJSON.Value) -> Bool {
        value[CoinProtocol.relationKey]?["rel_type"]?.string == "m.replace"
    }

    /// The `m.reference` target in the content, if the relation is one.
    static func reference(in object: Object) -> EventID? {
        guard let relation = object[CoinProtocol.relationKey], relation["rel_type"]?.string == "m.reference",
              let id = relation["event_id"]?.string else { return nil }
        return try? EventID(id)
    }

    public static func genesis(_ value: CanonicalJSON.Value) -> Genesis? {
        guard let object = checkedObject(value), object[CoinProtocol.relationKey] == nil,
              object["op"]?.string == "genesis", object["seq"]?.integer == 0, object["epoch"]?.integer == 0,
              let currency = object["currency"], let code = currency["code"]?.string, isCurrencyCode(code),
              let name = currency["name"]?.string, isName(name),
              let decimals = currency["decimals"]?.integer, (0...6).contains(decimals),
              let coordinator = object["coordinator"].flatMap(coordinator(_:))
        else { return nil }
        var cap: Int64?
        if let value = object["supply_cap"] {
            guard let number = value.integer, isAmount(number) else { return nil }
            cap = number
        }
        return Genesis(currency: CoinCurrency(code: code, name: name, decimals: Int(decimals)), supplyCap: cap, coordinator: coordinator)
    }

    public static func entry(type: CoinEventType, _ value: CanonicalJSON.Value, ledger: EventID) -> Entry? {
        guard type != .intent, let object = checkedObject(value), reference(in: object) == ledger,
              let seq = object["seq"]?.integer, seq >= 1, let prev = object["prev"]?.string, CoinHash.isHash(prev),
              let epoch = object["epoch"]?.integer, epoch >= 0, let op = object["op"]?.string,
              let operation = operation(op, object), operation.eventType == type
        else { return nil }
        return Entry(seq: seq, prev: prev, epoch: epoch, operation: operation)
    }

    public static func intent(_ value: CanonicalJSON.Value, sender: UserID, ledger: EventID) -> Intent? {
        guard let object = checkedObject(value), reference(in: object) == ledger,
              let opID = object["op_id"]?.string, (1...64).contains(opID.count),
              let amount = object["amount"]?.integer, isAmount(amount), let actionName = object["action"]?.string
        else { return nil }
        let action: Action
        switch actionName {
        case "transfer":
            guard let to = user(object["to"]), to != sender else { return nil }
            action = .transfer(to: to)
        case "burn":
            guard object["to"] == nil else { return nil }
            action = .burn
        default:
            return nil
        }
        let memo = optionalText(object["memo"], limit: CoinProtocol.maximumTextLength)
        guard memo.isValid else { return nil }
        var expiresAt: Int64?
        if let value = object["expires_at"] {
            guard let time = value.integer, time > 0 else { return nil }
            expiresAt = time
        }
        return Intent(opID: opID, action: action, amount: amount, memo: memo.text, expiresAt: expiresAt)
    }

    private static func operation(_ op: String, _ object: Object) -> Operation? {
        switch op {
        case "mint":
            guard let to = object["to"]?.string.flatMap(CoinAccount.init(wire:)), let amount = amount(object) else { return nil }
            return .mint(to: to, amount: amount)
        case "reward", "system_transfer":
            let reason = optionalText(object["reason"], limit: CoinProtocol.maximumTextLength)
            guard let to = user(object["to"]), let amount = amount(object), reason.isValid else { return nil }
            return op == "reward" ? .reward(to: to, amount: amount, reason: reason.text)
                : .systemTransfer(to: to, amount: amount, reason: reason.text)
        case "transfer":
            guard let intent = eventID(object["intent"]), let from = user(object["from"]), let to = user(object["to"]), from != to,
                  let amount = amount(object) else { return nil }
            return .transfer(intent: intent, from: from, to: to, amount: amount)
        case "burn":
            guard let intent = eventID(object["intent"]), let from = user(object["from"]), let amount = amount(object) else { return nil }
            return .burn(intent: intent, from: from, amount: amount)
        case "reject":
            guard let intent = eventID(object["intent"]), let reason = object["reason"]?.string.flatMap(RejectReason.init(rawValue:))
            else { return nil }
            return .reject(intent: intent, reason: reason)
        case "update":
            let name = optionalText(object["name"], limit: CoinProtocol.maximumNameLength)
            guard name.isValid, name.text.map(isName) ?? true else { return nil }
            var cap: Int64?
            if let value = object["supply_cap"] {
                guard let number = value.integer, isAmount(number) else { return nil }
                cap = number
            }
            guard name.text != nil || cap != nil else { return nil }
            return .update(name: name.text, supplyCap: cap)
        case "authority":
            guard let coordinator = object["coordinator"].flatMap(coordinator(_:)) else { return nil }
            return .authority(coordinator)
        case "takeover":
            guard let coordinator = object["coordinator"].flatMap(coordinator(_:)), let abandon = hashes(object["abandon"], required: false)
            else { return nil }
            return .takeover(coordinator, abandon: abandon)
        case "resolve":
            guard let abandon = hashes(object["abandon"], required: true) else { return nil }
            return .resolve(abandon: abandon)
        case "checkpoint":
            guard let supply = object["supply"]?.integer, (0...CoinProtocol.maximumAmount).contains(supply),
                  let members = object["balances"]?.object, members.count <= CoinProtocol.maximumCheckpointAccounts
            else { return nil }
            var balances: [CoinAccount: Int64] = [:]
            for (key, value) in members {
                guard let account = CoinAccount(wire: key), let amount = value.integer, isAmount(amount) else { return nil }
                balances[account] = amount
            }
            return .checkpoint(supply: supply, balances: balances)
        default:
            return nil
        }
    }

    private static func coordinator(_ value: CanonicalJSON.Value) -> CoinCoordinator? {
        guard let user = user(value["user"]), let raw = value["device"]?.string, let device = try? DeviceID(raw) else { return nil }
        return CoinCoordinator(user: user, device: device)
    }

    private static func user(_ value: CanonicalJSON.Value?) -> UserID? { value?.string.flatMap { try? UserID($0) } }
    private static func eventID(_ value: CanonicalJSON.Value?) -> EventID? { value?.string.flatMap { try? EventID($0) } }
    private static func amount(_ object: Object) -> Int64? { object["amount"]?.integer.flatMap { isAmount($0) ? $0 : nil } }
    static func isAmount(_ value: Int64) -> Bool { (1...CoinProtocol.maximumAmount).contains(value) }

    /// An optional text field: valid when absent, or a non-empty string of at most `limit` characters.
    private static func optionalText(_ value: CanonicalJSON.Value?, limit: Int) -> (isValid: Bool, text: String?) {
        guard let value else { return (true, nil) }
        guard let text = value.string, !text.isEmpty, text.count <= limit else { return (false, nil) }
        return (true, text)
    }

    private static func hashes(_ value: CanonicalJSON.Value?, required: Bool) -> [String]? {
        guard let value else { return required ? nil : [] }
        guard let items = value.array, !items.isEmpty || !required else { return nil }
        var result: [String] = []
        for item in items {
            guard let hash = item.string, CoinHash.isHash(hash) else { return nil }
            result.append(hash)
        }
        return result
    }

    static func isCurrencyCode(_ code: String) -> Bool {
        (1...12).contains(code.utf8.count) && code.utf8.allSatisfy { (0x41...0x5A).contains($0) || (0x30...0x39).contains($0) }
    }

    static func isName(_ name: String) -> Bool {
        (1...CoinProtocol.maximumNameLength).contains(name.count) && !name.allSatisfy(\.isWhitespace)
    }

    // MARK: Encoding (what a writer sends; tests and the coordinator use the same functions)

    private static func relation(to ledger: EventID) -> CanonicalJSON.Value {
        .object(["rel_type": .string("m.reference"), "event_id": .string(ledger.rawValue)])
    }

    private static func encode(_ coordinator: CoinCoordinator) -> CanonicalJSON.Value {
        .object(["user": .string(coordinator.user.rawValue), "device": .string(coordinator.device.rawValue)])
    }

    public static func content(of genesis: Genesis) -> Object {
        var object: Object = [
            "v": .integer(CoinProtocol.version), "seq": .integer(0), "epoch": .integer(0), "op": .string("genesis"),
            "currency": .object(["code": .string(genesis.currency.code), "name": .string(genesis.currency.name),
                                 "decimals": .integer(Int64(genesis.currency.decimals))]),
            "coordinator": encode(genesis.coordinator),
        ]
        if let cap = genesis.supplyCap { object["supply_cap"] = .integer(cap) }
        return object
    }

    public static func content(of intent: Intent, ledger: EventID) -> Object {
        var object: Object = [
            "v": .integer(CoinProtocol.version), "op_id": .string(intent.opID), "amount": .integer(intent.amount),
            CoinProtocol.relationKey: relation(to: ledger),
        ]
        switch intent.action {
        case .transfer(let to): object["action"] = .string("transfer"); object["to"] = .string(to.rawValue)
        case .burn: object["action"] = .string("burn")
        }
        if let memo = intent.memo { object["memo"] = .string(memo) }
        if let expiresAt = intent.expiresAt { object["expires_at"] = .integer(expiresAt) }
        return object
    }

    public static func content(of entry: Entry, ledger: EventID) -> Object {
        var object: Object = [
            "v": .integer(CoinProtocol.version), "seq": .integer(entry.seq), "prev": .string(entry.prev),
            "epoch": .integer(entry.epoch), "op": .string(entry.operation.name), CoinProtocol.relationKey: relation(to: ledger),
        ]
        func set(_ key: String, _ text: String?) { if let text { object[key] = .string(text) } }
        switch entry.operation {
        case .mint(let to, let amount):
            set("to", to.rawValue); object["amount"] = .integer(amount)
        case .reward(let to, let amount, let reason), .systemTransfer(let to, let amount, let reason):
            set("to", to.rawValue); object["amount"] = .integer(amount); set("reason", reason)
        case .transfer(let intent, let from, let to, let amount):
            set("intent", intent.rawValue); set("from", from.rawValue); set("to", to.rawValue); object["amount"] = .integer(amount)
        case .burn(let intent, let from, let amount):
            set("intent", intent.rawValue); set("from", from.rawValue); object["amount"] = .integer(amount)
        case .reject(let intent, let reason):
            set("intent", intent.rawValue); set("reason", reason.rawValue)
        case .update(let name, let cap):
            set("name", name); if let cap { object["supply_cap"] = .integer(cap) }
        case .authority(let coordinator):
            object["coordinator"] = encode(coordinator)
        case .takeover(let coordinator, let abandon):
            object["coordinator"] = encode(coordinator)
            if !abandon.isEmpty { object["abandon"] = .array(abandon.map(CanonicalJSON.Value.string)) }
        case .resolve(let abandon):
            object["abandon"] = .array(abandon.map(CanonicalJSON.Value.string))
        case .checkpoint(let supply, let balances):
            object["supply"] = .integer(supply)
            object["balances"] = .object(Dictionary(uniqueKeysWithValues: balances.map { ($0.key.rawValue, .integer($0.value)) }))
        }
        return object
    }
}
