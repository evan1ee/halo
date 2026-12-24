import Foundation
import HaloFoundation

/// Computes a Coin ledger from its events (docs/ARCHITECTURE_RATIONALE.md, ADR-0032). The same events give the same state on every
/// device, in any arrival order: the chain is walked by `prev` hash and `seq`, children are tried in hash order, and nothing depends
/// on timestamps except intent expiry. Pure; works on Linux.
public enum CoinReducer {
    /// The ledger created by `genesis`, from every event that relates to it (`events` may contain anything; unrelated events are
    /// ignored). Nil when the genesis isn't a valid, readable genesis from a proven sender: there is no ledger.
    public static func reduce(genesis: CoinEvent, events: [CoinEvent]) -> CoinLedgerState? {
        guard genesis.isProven, genesis.type == CoinEventType.config.rawValue, genesis.relatesTo == nil, case .content(let value) = genesis.payload,
              !CoinWire.isEdit(value), let object = value.object, let decoded = CoinWire.genesis(value)
        else { return nil }
        let context = Context(genesis: genesis, decoded: decoded, object: object, events: events)
        return context.run()
    }

    // MARK: Inputs

    struct ChainItem {
        let event: CoinEvent
        let type: CoinEventType
        let entry: CoinWire.Entry
        let hash: String
    }

    struct IntentItem {
        let event: CoinEvent
        let intent: CoinWire.Intent
        var key: String { event.sender.rawValue + "\u{0}" + intent.opID }
    }

    /// The mutable part of a walk: the ledger at one position of the chain.
    struct Walk {
        var currency: CoinCurrency
        var supplyCap: Int64?
        var coordinator: CoinCoordinator
        var epoch: Int64
        var head: CoinChainPosition
        var supply: Int64 = 0
        var balances: [CoinAccount: Int64] = [:]
        var history: [CoinAppliedEntry] = []
        var consumedIntents: Set<EventID> = []
        var consumedKeys: Set<String> = []
        var abandoned: Set<String> = []
        var authors: Set<UserID>
        var incomplete = false
        /// Stopped at an entry whose sender isn't proven; counts as incomplete.
        var unproven = false
        var degraded = false
        var frozen = false
        var forkPoint: CoinChainPosition?
        /// Entries that couldn't be decided (their intent is missing): what follows them isn't a gap of its own.
        var blocked: Set<String> = []

        func balance(_ account: CoinAccount) -> Int64 { balances[account] ?? 0 }

        mutating func credit(_ account: CoinAccount, _ amount: Int64) -> Bool {
            let (sum, overflow) = balance(account).addingReportingOverflow(amount)
            guard !overflow, sum <= CoinProtocol.maximumAmount else { return false }
            balances[account] = sum
            return true
        }

        /// Debits, keeping only non-zero balances so that equal ledgers compare equal.
        mutating func debit(_ account: CoinAccount, _ amount: Int64) -> Bool {
            let current = balance(account)
            guard current >= amount else { return false }
            balances[account] = current == amount ? nil : current - amount
            return true
        }
    }

    enum Outcome {
        case applied(Walk)
        case invalid(CoinIssueReason)
        /// Can't be decided with the events this device holds.
        case blocked(CoinIssueReason)
    }

    // MARK: Context

    struct Context {
        let genesis: CoinEvent
        let decoded: CoinWire.Genesis
        let ledger: EventID
        let genesisHash: String
        var children: [String: [ChainItem]] = [:]
        var chainItems: [ChainItem] = []
        var intents: [EventID: IntentItem] = [:]
        var redactedIntents: [EventID: UserID] = [:]
        /// Chain-typed events that are redacted, undecryptable or unreadable, with what they make the ledger.
        var unreadable: [(event: CoinEvent, reason: CoinIssueReason)] = []
        var issues: Set<CoinIssue> = []

        init(genesis: CoinEvent, decoded: CoinWire.Genesis, object: [String: CanonicalJSON.Value], events: [CoinEvent]) {
            self.genesis = genesis
            self.decoded = decoded
            ledger = genesis.eventID
            genesisHash = CoinHash.entryHash(type: CoinEventType.config.rawValue, content: object, sender: genesis.sender,
                                             room: genesis.room, ledger: nil)
            for event in Self.unique(events) where event.eventID != genesis.eventID {
                guard event.relatesTo == ledger else { continue }
                guard event.room == genesis.room else { issues.insert(CoinIssue(eventID: event.eventID, reason: .wrongRoom)); continue }
                classify(event)
            }
            for key in children.keys {
                children[key]?.sort { lhs, rhs in
                    if lhs.hash != rhs.hash { return lhs.hash < rhs.hash }
                    return Array(lhs.event.eventID.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.event.eventID.rawValue.utf8))
                }
            }
        }

        /// One copy per event ID, by `CoinEvent.preferred`.
        static func unique(_ events: [CoinEvent]) -> [CoinEvent] {
            var best: [EventID: CoinEvent] = [:]
            for event in events {
                if let existing = best[event.eventID], CoinEvent.preferred(existing, over: event) { continue }
                best[event.eventID] = event
            }
            return best.values.sorted { Array($0.eventID.rawValue.utf8).lexicographicallyPrecedes(Array($1.eventID.rawValue.utf8)) }
        }

        mutating func classify(_ event: CoinEvent) {
            let type = event.type.flatMap(CoinEventType.init(rawValue:))
            switch event.payload {
            case .undecryptable:
                unreadable.append((event, .undecryptable))
            case .redacted:
                if type == .intent { redactedIntents[event.eventID] = event.sender } else if type != nil { unreadable.append((event, .redacted)) }
            case .content(let value):
                guard let type else { return }
                if CoinWire.isEdit(value) { issues.insert(CoinIssue(eventID: event.eventID, reason: .edited)); return }
                if type == .intent {
                    guard let intent = CoinWire.intent(value, sender: event.sender, ledger: ledger) else {
                        issues.insert(CoinIssue(eventID: event.eventID, reason: .malformed))
                        return
                    }
                    // Never pending, so the coordinator can't settle a request its member didn't make.
                    guard event.isProven else { issues.insert(CoinIssue(eventID: event.eventID, reason: .unprovenSender)); return }
                    intents[event.eventID] = IntentItem(event: event, intent: intent)
                    return
                }
                guard let object = value.object, let entry = CoinWire.entry(type: type, value, ledger: ledger) else {
                    issues.insert(CoinIssue(eventID: event.eventID, reason: .malformed))
                    unreadable.append((event, .malformed))
                    return
                }
                let hash = CoinHash.entryHash(type: type.rawValue, content: object, sender: event.sender, room: event.room, ledger: ledger)
                let item = ChainItem(event: event, type: type, entry: entry, hash: hash)
                chainItems.append(item)
                children[entry.prev, default: []].append(item)
            }
        }

        // MARK: Run

        func run() -> CoinLedgerState {
            var issues = self.issues
            var visited: Set<String> = []
            var invalid: Set<String> = []
            let start = Walk(currency: decoded.currency, supplyCap: decoded.supplyCap, coordinator: decoded.coordinator, epoch: 0,
                             head: CoinChainPosition(seq: 0, hash: genesisHash, eventID: genesis.eventID),
                             authors: [genesis.sender, decoded.coordinator.user])
            var result = walk(start, visited: &visited, invalid: &invalid, issues: &issues)
            classifyLeftovers(&result, visited: visited, invalid: invalid, issues: &issues)

            let status: CoinLedgerStatus = result.frozen ? .frozen : result.degraded ? .degraded
                : result.incomplete || result.unproven ? .incomplete : .complete
            return CoinLedgerState(
                ledgerID: ledger, room: genesis.room, issuer: genesis.sender, currency: result.currency, supplyCap: result.supplyCap,
                coordinator: result.coordinator, epoch: result.epoch, head: result.head, supply: result.supply, balances: result.balances,
                status: status, issues: issues.sorted(), history: result.history, pendingIntents: pending(after: result),
                forkPoint: result.forkPoint, isHeldByUnprovenOnly: status == .incomplete && !result.incomplete)
        }

        /// Walks from `start` to a head, a fork or a gap.
        func walk(_ start: Walk, visited: inout Set<String>, invalid: inout Set<String>, issues: inout Set<CoinIssue>) -> Walk {
            var current = start
            while true {
                var valid: [(item: ChainItem, next: Walk)] = []
                var blocked = false
                var unproven: Set<String> = []
                for child in children[current.head.hash] ?? [] {
                    visited.insert(child.hash)
                    guard child.entry.seq == current.head.seq + 1 else {
                        if current.authors.contains(child.event.sender) { invalid.insert(child.hash) }
                        issues.insert(CoinIssue(eventID: child.event.eventID, reason: .wrongSequence))
                        continue
                    }
                    if !child.event.isProven, mayFollow(child, current) {
                        unproven.insert(child.hash)
                        issues.insert(CoinIssue(eventID: child.event.eventID, reason: .unprovenSender))
                        continue
                    }
                    switch apply(child, to: current, issues: &issues) {
                    case .applied(let next):
                        // The same valid entry delivered twice (a re-queued append) has the same hash: the first by event ID counts,
                        // the copy is a duplicate, not a second branch.
                        if valid.contains(where: { $0.item.hash == child.hash }) {
                            issues.insert(CoinIssue(eventID: child.event.eventID, reason: .duplicate))
                        } else {
                            valid.append((child, next))
                        }
                    case .invalid(let reason):
                        if current.authors.contains(child.event.sender) { invalid.insert(child.hash) }
                        issues.insert(CoinIssue(eventID: child.event.eventID, reason: reason))
                    case .blocked(let reason):
                        blocked = true
                        current.blocked.insert(child.hash)
                        issues.insert(CoinIssue(eventID: child.event.eventID, reason: reason))
                    }
                }
                if blocked {
                    current.incomplete = true
                    current.blocked.formUnion(unproven)
                    return current
                }
                switch valid.count {
                case 0:
                    current.unproven = !unproven.isEmpty
                    current.blocked.formUnion(unproven)
                    return current
                case 1:
                    current = valid[0].next
                default:
                    return fork(at: current, valid, visited: &visited, invalid: &invalid, issues: &issues)
                }
            }
        }

        /// Two or more valid entries on one predecessor: the branch whose issuer entries abandon every other one wins;
        /// otherwise the ledger is frozen at the fork point.
        func fork(at point: Walk, _ branches: [(item: ChainItem, next: Walk)], visited: inout Set<String>, invalid: inout Set<String>,
                  issues: inout Set<CoinIssue>) -> Walk {
            let siblings = Set(branches.map(\.item.hash))
            var outcomes: [(item: ChainItem, end: Walk)] = []
            var branchIssues: [Set<CoinIssue>] = []
            for branch in branches {
                var local = issues
                outcomes.append((branch.item, walk(branch.next, visited: &visited, invalid: &invalid, issues: &local)))
                branchIssues.append(local)
            }
            let winners = outcomes.indices.filter { index in
                siblings.subtracting([outcomes[index].item.hash]).isSubset(of: outcomes[index].end.abandoned)
            }
            if winners.count == 1, let winner = winners.first {
                issues.formUnion(branchIssues[winner])
                for (index, outcome) in outcomes.enumerated() where index != winner {
                    issues.insert(CoinIssue(eventID: outcome.item.event.eventID, reason: .abandoned))
                }
                return outcomes[winner].end
            }
            for local in branchIssues { issues.formUnion(local) }
            var frozen = point
            frozen.frozen = true
            frozen.forkPoint = point.head
            for branch in branches { issues.insert(CoinIssue(eventID: branch.item.event.eventID, reason: .fork)) }
            for outcome in outcomes { frozen.authors.formUnion(outcome.end.authors) }
            return frozen
        }

        // MARK: Rules

        func apply(_ item: ChainItem, to walk: Walk, issues: inout Set<CoinIssue>) -> Outcome {
            let event = item.event, entry = item.entry
            var next = walk
            // The coordinator's entry with no known device may be the real one: it can't be checked, so it isn't skipped as
            // forged either. A known other device, or another user, is `unauthorized` below.
            if event.senderDevice == nil, event.sender == walk.coordinator.user, entry.operation.needsCoordinator {
                return .blocked(.unknownDevice)
            }
            switch entry.operation {
            case .takeover(let coordinator, let abandon):
                guard event.sender == genesis.sender else { return .invalid(.unauthorized) }
                guard entry.epoch == walk.epoch + 1 else { return .invalid(.wrongEpoch) }
                next.coordinator = coordinator
                next.epoch = entry.epoch
                next.authors.insert(coordinator.user)
                next.abandoned.formUnion(abandon)
            case .resolve(let abandon):
                guard event.sender == genesis.sender else { return .invalid(.unauthorized) }
                guard entry.epoch == walk.epoch else { return .invalid(.wrongEpoch) }
                next.abandoned.formUnion(abandon)
            case .authority(let coordinator):
                guard isCoordinator(event, walk) else { return .invalid(.unauthorized) }
                guard entry.epoch == walk.epoch + 1 else { return .invalid(.wrongEpoch) }
                next.coordinator = coordinator
                next.epoch = entry.epoch
                next.authors.insert(coordinator.user)
            default:
                guard isCoordinator(event, walk) else { return .invalid(.unauthorized) }
                guard entry.epoch == walk.epoch else { return .invalid(.wrongEpoch) }
                if let reason = applyCoordinatorOperation(item, to: &next, issues: &issues) { return reason }
            }
            next.head = CoinChainPosition(seq: entry.seq, hash: item.hash, eventID: event.eventID)
            next.history.append(CoinAppliedEntry(position: next.head, type: item.type, op: entry.operation.name, sender: event.sender,
                                                 timestamp: event.timestamp, operation: entry.operation))
            return .applied(next)
        }

        /// Whether `item`, whose sender isn't proven, could be the next entry if it were: the right user, on the coordinator's device where
        /// that counts (or on one this device can't tell), in the right epoch. If not, `apply` says what is wrong with it.
        func mayFollow(_ item: ChainItem, _ walk: Walk) -> Bool {
            let event = item.event, operation = item.entry.operation
            if operation.needsCoordinator {
                guard event.sender == walk.coordinator.user, event.senderDevice == nil || event.senderDevice == walk.coordinator.device else { return false }
            } else {
                guard event.sender == genesis.sender else { return false }
            }
            return item.entry.epoch == walk.epoch + (operation.startsEpoch ? 1 : 0)
        }

        /// The epoch's coordinator user **and** device: an entry with no known device never qualifies.
        func isCoordinator(_ event: CoinEvent, _ walk: Walk) -> Bool {
            event.sender == walk.coordinator.user && event.senderDevice == walk.coordinator.device
        }

        /// Nil when applied to `next`; otherwise why not.
        func applyCoordinatorOperation(_ item: ChainItem, to next: inout Walk, issues: inout Set<CoinIssue>) -> Outcome? {
            switch item.entry.operation {
            case .mint(let to, let amount):
                if let outcome = mint(amount: amount, to: to, into: &next) { return outcome }
            case .reward(let to, let amount, _):
                if let outcome = mint(amount: amount, to: CoinAccount(to), into: &next) { return outcome }
            case .systemTransfer(let to, let amount, _):
                guard next.debit(.treasury, amount) else { return .invalid(.insufficientBalance) }
                guard next.credit(CoinAccount(to), amount) else { return .invalid(.overflow) }
            case .transfer(let intentID, let from, let to, let amount):
                if let outcome = consume(intentID, from: from, action: .transfer(to: to), amount: amount, item: item, into: &next, issues: &issues) {
                    return outcome
                }
                guard next.debit(CoinAccount(from), amount) else { return .invalid(.insufficientBalance) }
                guard next.credit(CoinAccount(to), amount) else { return .invalid(.overflow) }
            case .burn(let intentID, let from, let amount):
                if let outcome = consume(intentID, from: from, action: .burn, amount: amount, item: item, into: &next, issues: &issues) {
                    return outcome
                }
                guard next.debit(CoinAccount(from), amount) else { return .invalid(.insufficientBalance) }
                next.supply -= amount
            case .reject(let intentID, _):
                guard !next.consumedIntents.contains(intentID) else { return .invalid(.intentConsumed) }
                if let intent = intents[intentID] {
                    guard !next.consumedKeys.contains(intent.key) else { return .invalid(.intentConsumed) }
                    next.consumedKeys.insert(intent.key)
                }
                next.consumedIntents.insert(intentID)
            case .update(let name, let cap):
                if let cap {
                    guard cap >= next.supply else { return .invalid(.capExceeded) }
                    next.supplyCap = cap
                }
                if let name { next.currency = CoinCurrency(code: next.currency.code, name: name, decimals: next.currency.decimals) }
            case .checkpoint(let supply, let balances):
                guard supply == next.supply, balances.filter({ $0.value != 0 }) == next.balances else { return .invalid(.checkpointMismatch) }
            case .authority, .takeover, .resolve:
                return .invalid(.malformed)  // handled by `apply`
            }
            return nil
        }

        func mint(amount: Int64, to account: CoinAccount, into next: inout Walk) -> Outcome? {
            let (supply, overflow) = next.supply.addingReportingOverflow(amount)
            guard !overflow, supply <= CoinProtocol.maximumAmount else { return .invalid(.overflow) }
            guard supply <= (next.supplyCap ?? CoinProtocol.maximumAmount) else { return .invalid(.capExceeded) }
            guard next.credit(account, amount) else { return .invalid(.overflow) }
            next.supply = supply
            return nil
        }

        /// Checks a transfer's or burn's intent and consumes it. Nil when it may be applied.
        func consume(_ intentID: EventID, from: UserID, action: CoinWire.Action, amount: Int64, item: ChainItem, into next: inout Walk,
                     issues: inout Set<CoinIssue>) -> Outcome? {
            guard !next.consumedIntents.contains(intentID) else { return .invalid(.intentConsumed) }
            if let intent = intents[intentID] {
                guard intent.event.sender == from, intent.intent.action == action, intent.intent.amount == amount else {
                    return .invalid(.intentMismatch)
                }
                guard !next.consumedKeys.contains(intent.key) else { return .invalid(.intentConsumed) }
                if let expiresAt = intent.intent.expiresAt, item.event.timestamp > expiresAt { return .invalid(.intentExpired) }
                next.consumedKeys.insert(intent.key)
            } else if let sender = redactedIntents[intentID] {
                // The terms can't be checked any more; the sender still can.
                guard sender == from else { return .invalid(.intentMismatch) }
                next.degraded = true
                issues.insert(CoinIssue(eventID: intentID, reason: .intentRedacted))
            } else {
                return .blocked(.intentMissing)
            }
            next.consumedIntents.insert(intentID)
            return nil
        }

        // MARK: After the walk

        /// Gaps, redactions and entries built on invalid ones. Only the issuer and coordinators the chain names count:
        /// anyone else's events can't make a ledger incomplete or degraded.
        func classifyLeftovers(_ result: inout Walk, visited: Set<String>, invalid: Set<String>, issues: inout Set<CoinIssue>) {
            let authors = result.authors
            var byHash: [String: ChainItem] = [:]
            for item in chainItems { byHash[item.hash] = item }
            for item in chainItems where !visited.contains(item.hash) && authors.contains(item.event.sender) {
                // Follow the predecessors back to the first one that explains why this entry was never reached.
                var prev = item.entry.prev
                var cause: CoinIssueReason? = .unknownPredecessor
                for _ in 0...chainItems.count {
                    if result.blocked.contains(prev) { cause = nil; break }  // behind an undecided entry: already incomplete
                    if invalid.contains(prev) { cause = .invalidPredecessor; break }
                    guard let parent = byHash[prev], !visited.contains(parent.hash) else {
                        cause = byHash[prev] == nil ? .unknownPredecessor : .invalidPredecessor
                        break
                    }
                    prev = parent.entry.prev
                }
                guard let cause else { continue }
                if !item.event.isProven {
                    // An unproven entry can't damage a ledger. It still says something is missing, until the chain has passed its place.
                    issues.insert(CoinIssue(eventID: item.event.eventID, reason: .unprovenSender))
                    if cause == .unknownPredecessor, item.entry.seq > result.head.seq { result.unproven = true }
                    continue
                }
                issues.insert(CoinIssue(eventID: item.event.eventID, reason: cause))
                if cause == .invalidPredecessor { result.degraded = true } else { result.incomplete = true }
            }
            for (event, reason) in unreadable where authors.contains(event.sender) {
                issues.insert(CoinIssue(eventID: event.eventID, reason: reason))
                if reason == .redacted { result.degraded = true } else { result.incomplete = true }
            }
        }

        /// Valid intents the chain hasn't consumed, one per `(sender, op_id)`, by `(origin_server_ts, event_id)`.
        func pending(after walk: Walk) -> [EventID] {
            var seen = walk.consumedKeys
            return intents.values
                .filter { !walk.consumedIntents.contains($0.event.eventID) }
                .sorted { lhs, rhs in
                    if lhs.event.timestamp != rhs.event.timestamp { return lhs.event.timestamp < rhs.event.timestamp }
                    return Array(lhs.event.eventID.rawValue.utf8).lexicographicallyPrecedes(Array(rhs.event.eventID.rawValue.utf8))
                }
                .filter { seen.insert($0.key).inserted }
                .map(\.event.eventID)
        }
    }
}
