import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import Observation

/// What the wallet needs from the app besides the Coin service.
public struct CoinWalletEnvironment: Sendable {
    /// A person's name in `room`, or nil: the wallet then shows the part of the ID before the colon.
    public var displayName: @Sendable (UserID, RoomID) async -> String?
    public var roomName: @Sendable (RoomID) async -> String?
    /// Joined encrypted rooms a ledger can be started in, by name.
    public var encryptedRooms: @Sendable () async -> [CoinRoomChoice]
    /// A new stream per call; yields whenever the index changed.
    public var changes: @MainActor @Sendable () -> AsyncStream<Void>
    /// The people who can be sent points in `room`: joined or invited, not banned, never the person themself.
    public var members: @Sendable (RoomID) async -> [CoinMember]

    public init(displayName: @escaping @Sendable (UserID, RoomID) async -> String? = { _, _ in nil },
                roomName: @escaping @Sendable (RoomID) async -> String? = { _ in nil },
                encryptedRooms: @escaping @Sendable () async -> [CoinRoomChoice] = { [] },
                changes: @escaping @MainActor @Sendable () -> AsyncStream<Void> = { AsyncStream { $0.finish() } },
                members: @escaping @Sendable (RoomID) async -> [CoinMember] = { _ in [] }) {
        self.displayName = displayName
        self.roomName = roomName
        self.encryptedRooms = encryptedRooms
        self.changes = changes
        self.members = members
    }
}

/// Someone points can be sent to, from a chat (`CoinSendSheet`).
public struct CoinMember: Sendable, Hashable, Identifiable {
    public let id: UserID
    public let name: String
    public init(id: UserID, name: String) { self.id = id; self.name = name }
}

public struct CoinRoomChoice: Sendable, Hashable, Identifiable {
    public let id: RoomID
    public let name: String
    public init(id: RoomID, name: String) { self.id = id; self.name = name }
}

/// One ledger as the wallet shows it: never a stored balance, always the reducer's state (ADR-0032).
public struct CoinWalletLedger: Sendable, Equatable, Identifiable {
    public let state: CoinLedgerState
    public let roomName: String?
    public let me: UserID?
    public var id: EventID { state.ledgerID }
    /// Nil while the ledger is incomplete: a balance from part of the history is never shown.
    public var myBalance: Int64? {
        guard isKnown else { return nil }
        return me.map { state.balance(of: CoinAccount($0)) } ?? 0
    }
    /// Balances are known and actions allowed only when the ledger isn't incomplete; sending needs it complete.
    public var isKnown: Bool { state.status != .incomplete }
    public var canSend: Bool { state.status == .complete && (myBalance ?? 0) > 0 }
    /// The coordinator can also add points past entries that only can't be proven: the new entry takes their place.
    public var canMint: Bool { isKnown || state.isHeldByUnprovenOnly }
    public var isCoordinator: Bool { me == state.coordinator.user }
    public var isIssuer: Bool { me == state.issuer }
}

/// A ledger a discovery marker declares whose start this device can't read: shown incomplete, with no balance or action.
public struct CoinWalletDeclared: Sendable, Equatable, Identifiable {
    public let ledger: CoinDeclaredLedger
    public let roomName: String?
    public var id: EventID { ledger.id }
}

/// Halo Coin's wallet (behind a debug-only entry until the founder signs off the copy): every ledger the person
/// can see, its status, their balance, and the actions their role allows.
@MainActor @Observable
public final class CoinWalletViewModel {
    public enum Content: Equatable {
        case loading
        case loaded
        /// The index can't be read now (the phone is locked).
        case locked
        case failed(String)
    }

    public private(set) var ledgers: [CoinWalletLedger] = []
    public private(set) var declared: [CoinWalletDeclared] = []
    public private(set) var content = Content.loading
    public private(set) var me: CoinCoordinator?
    public private(set) var names: [UserID: String] = [:]
    /// The last action's problem, shown under the form; nil when it went out.
    public var actionError: String?

    public let service: CoinService
    let environment: CoinWalletEnvironment

    public init(service: CoinService, environment: CoinWalletEnvironment) {
        self.service = service
        self.environment = environment
    }

    public func ledger(_ id: EventID) -> CoinWalletLedger? { ledgers.first { $0.id == id } }

    /// The ledgers of one chat, the ones the person can send from first.
    public func ledgers(in room: RoomID) -> [CoinWalletLedger] {
        ledgers.filter { $0.state.room == room }.sorted { ($0.canSend ? 0 : 1, $0.state.currency.name) < ($1.canSend ? 0 : 1, $1.state.currency.name) }
    }

    public func name(of user: UserID) -> String {
        if user == me?.user { return String(localized: "You", bundle: .module) }
        return names[user] ?? String(user.rawValue.dropFirst().prefix { $0 != ":" })
    }

    // MARK: Loading

    public func load() async {
        me = await service.me()
        do {
            var loaded: [CoinWalletLedger] = []
            for indexed in try await service.allLedgers() {
                guard let state = indexed.reduced() else { continue }
                loaded.append(CoinWalletLedger(state: state, roomName: await environment.roomName(indexed.room), me: me?.user))
            }
            ledgers = loaded
            var found: [CoinWalletDeclared] = []
            for ledger in (try? await service.declaredLedgers()) ?? [] {  // best-effort: without room state the index's ledgers still show
                found.append(CoinWalletDeclared(ledger: ledger, roomName: await environment.roomName(ledger.room)))
            }
            declared = found
            content = .loaded
            for ledger in loaded {
                for user in ledger.state.balances.keys.compactMap(\.user) where names[user] == nil && user != me?.user {
                    if let name = await environment.displayName(user, ledger.state.room) { names[user] = name }
                }
            }
        } catch {
            content = error == .storage(.unavailable) ? .locked : .failed(HaloErrorCopy.message(for: error))
        }
    }

    /// Loads, then again on each index write; ends when the task is cancelled.
    public func run() async {
        await load()
        for await _ in environment.changes() {
            if Task.isCancelled { return }
            await load()
        }
    }

    /// Reads the ledger from the server first (a repair), then everything again.
    public func open(_ id: EventID) async {
        guard let ledger = ledger(id) else { return }
        _ = try? await service.open(id, in: ledger.state.room)  // best-effort: offline, the stored rows are shown
        await load()
    }

    // MARK: Actions

    /// Asks the coordinator to move `amountText` to `recipient` (a Matrix ID). Returns whether the intent was queued.
    @discardableResult
    public func send(_ amountText: String, to recipient: String, in id: EventID) async -> Bool {
        guard let ledger = ledger(id) else { return false }
        guard let to = try? UserID(recipient.trimmingCharacters(in: .whitespaces)), to != me?.user else {
            actionError = String(localized: "Enter someone's Matrix ID, like @name:server.org.", bundle: .module)
            return false
        }
        guard let amount = amount(amountText, ledger: ledger, atMost: ledger.myBalance ?? 0) else { return false }
        return await run { [service] in try await service.request(.transfer(to: to), amount: amount, ledger: id, in: ledger.state.room) }
    }

    @discardableResult
    public func burn(_ amountText: String, in id: EventID) async -> Bool {
        guard let ledger = ledger(id), let amount = amount(amountText, ledger: ledger, atMost: ledger.myBalance ?? 0) else { return false }
        return await run { [service] in try await service.request(.burn, amount: amount, ledger: id, in: ledger.state.room) }
    }

    /// The coordinator adds points to `recipient` (empty: the treasury).
    @discardableResult
    public func mint(_ amountText: String, to recipient: String, in id: EventID) async -> Bool {
        guard let ledger = ledger(id) else { return false }
        let trimmed = recipient.trimmingCharacters(in: .whitespaces)
        let account: CoinAccount
        if trimmed.isEmpty {
            account = .treasury
        } else if let user = try? UserID(trimmed) {
            account = CoinAccount(user)
        } else {
            actionError = String(localized: "Enter someone's Matrix ID, like @name:server.org.", bundle: .module)
            return false
        }
        let room = (ledger.state.supplyCap ?? CoinProtocol.maximumAmount) - ledger.state.supply
        guard let amount = amount(amountText, ledger: ledger, atMost: room) else { return false }
        return await run { [service] in try await service.append(.mint(to: account, amount: amount), ledger: id, in: ledger.state.room) }
    }

    /// Starts a ledger in `room` with this device as coordinator.
    @discardableResult
    public func create(code: String, name: String, decimals: Int, cap capText: String, in room: RoomID) async -> Bool {
        let code = code.trimmingCharacters(in: .whitespaces).uppercased(), name = name.trimmingCharacters(in: .whitespaces)
        guard code.count <= 12, !code.isEmpty, code.allSatisfy({ ("A"..."Z").contains($0) || ("0"..."9").contains($0) }) else {
            actionError = String(localized: "A code has 1 to 12 letters A–Z or digits.", bundle: .module)
            return false
        }
        guard !name.isEmpty, name.count <= 64 else {
            actionError = String(localized: "A name has 1 to 64 characters.", bundle: .module)
            return false
        }
        var cap: Int64?
        if !capText.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let parsed = CoinAmountText.parse(capText, decimals: decimals) else {
                actionError = String(localized: "Enter a whole amount above zero.", bundle: .module)
                return false
            }
            cap = parsed
        }
        let currency = CoinCurrency(code: code, name: name, decimals: decimals), supplyCap = cap
        return await run { [service] in try await service.createLedger(in: room, currency: currency, supplyCap: supplyCap) }
    }

    /// Encrypted chats that have no points yet: a chat has only one kind.
    public func encryptedRooms() async -> [CoinRoomChoice] {
        let taken = Set(ledgers.map(\.state.room) + declared.map(\.ledger.room))
        return await environment.encryptedRooms().filter { !taken.contains($0.id) }
    }

    private func amount(_ text: String, ledger: CoinWalletLedger, atMost limit: Int64) -> Int64? {
        guard let amount = CoinAmountText.parse(text, decimals: ledger.state.currency.decimals) else {
            actionError = String(localized: "Enter an amount above zero.", bundle: .module)
            return nil
        }
        guard amount <= limit else {
            actionError = String(localized: "That's more than there is.", bundle: .module)
            return nil
        }
        return amount
    }

    private func run(_ action: @Sendable () async throws -> Void) async -> Bool {
        do {
            try await action()
            actionError = nil
            return true
        } catch {
            actionError = HaloErrorCopy.message(for: error as? HaloError ?? .internal(code: "COIN_ACTION"), during: .useCoin)  // l10n:exempt: error code
            return false
        }
    }
}
