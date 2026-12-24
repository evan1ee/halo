import Foundation
import HaloApplication
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import FeatureCoin

@Suite("CoinAmountText")
struct CoinAmountTextTests {
    @Test("Typed amounts become integers in the smallest unit; anything odd is refused")
    func parse() {
        #expect(CoinAmountText.parse("12.5", decimals: 2) == 1250)
        #expect(CoinAmountText.parse("12,50", decimals: 2) == 1250)
        #expect(CoinAmountText.parse(".5", decimals: 1) == 5)
        #expect(CoinAmountText.parse("7", decimals: 0) == 7)
        for bad in ["", "0", "0.00", "-1", "1.234", "1.", "1e3", "abc", "1.2.3", "99999999999999999"] {
            #expect(CoinAmountText.parse(bad, decimals: 2) == nil, "\(bad)")
        }
        #expect(CoinAmountText.parse("1.5", decimals: 0) == nil)
    }

    @Test("Integers show with the currency's decimals")
    func format() {
        #expect(CoinAmountText.format(1250, decimals: 2) == "12.50")
        #expect(CoinAmountText.format(5, decimals: 2) == "0.05")
        #expect(CoinAmountText.format(-5, decimals: 1) == "-0.5")
        #expect(CoinAmountText.format(42, decimals: 0) == "42")
    }
}

@MainActor
@Suite("CoinWalletViewModel (M27-6)")
struct CoinWalletViewModelTests {
    // swiftlint:disable force_try
    nonisolated static let room = try! RoomID("!coin:x.org")
    nonisolated static let alice = try! UserID("@alice:x.org")
    nonisolated static let bob = try! UserID("@bob:x.org")
    nonisolated static let device = try! DeviceID("ALICEDEV")
    nonisolated static let ledger = try! EventID("$g")
    // swiftlint:enable force_try

    final class NoRepair: CoinIndexRepairPort {
        func repairCoin(ledger: EventID, in room: RoomID) async throws(HaloError) {}
    }

    @MainActor struct Stage {
        let index = FakeSearchIndex()
        let transport = FakeCoinLedgerSource()
        let model: CoinWalletViewModel

        init(me: UserID = CoinWalletViewModelTests.alice) {
            let identity = CoinCoordinator(user: me, device: CoinWalletViewModelTests.device)
            let service = CoinService(index: index, repair: NoRepair(), transport: transport, outbox: FakeCoinOutbox(), identity: { identity },
                                      isMember: { _, _ in true })
            model = CoinWalletViewModel(service: service, environment: CoinWalletEnvironment(
                displayName: { user, _ in user == CoinWalletViewModelTests.bob ? "Bob" : nil },
                roomName: { _ in "Book club" }))
        }

        /// Alice's ledger (2 decimals, cap 100.00) with 10.00 minted to Bob.
        func seed() async throws {
            let genesisOut = CoinOutgoing.genesis(CoinWire.Genesis(currency: CoinCurrency(code: "STAR", name: "Stars", decimals: 2), supplyCap: 10_000,
                                                                   coordinator: CoinCoordinator(user: CoinWalletViewModelTests.alice,
                                                                                                device: CoinWalletViewModelTests.device)))
            let mint = CoinOutgoing.entry(CoinWire.Entry(seq: 1, prev: genesisOut.hash(sender: CoinWalletViewModelTests.alice, room: CoinWalletViewModelTests.room, ledger: nil),
                                                         epoch: 0, operation: .mint(to: CoinAccount(CoinWalletViewModelTests.bob), amount: 1_000)),
                                          ledger: CoinWalletViewModelTests.ledger)
            var events: [SearchLiveEvent] = []
            for (id, out) in [("$g", genesisOut), ("$m", mint)] {
                let event = try #require(CoinEvent.decoded(eventID: try EventID(id), room: CoinWalletViewModelTests.room, sender: CoinWalletViewModelTests.alice,
                                                           senderDevice: CoinWalletViewModelTests.device, timestamp: 1, type: out.type.rawValue,
                                                           contentJSON: out.contentJSON, isProven: true))
                events.append(.coin(event))
            }
            try await index.apply([.live(events)])
        }
    }

    @Test("Loads every ledger with the person's balance, role, room and names")
    func load() async throws {
        let stage = Stage(me: Self.bob)
        try await stage.seed()
        await stage.model.load()
        let ledger = try #require(stage.model.ledgers.first)
        #expect(stage.model.content == .loaded)
        #expect(ledger.myBalance == 1_000 && !ledger.isCoordinator && ledger.roomName == "Book club")
        #expect(stage.model.name(of: Self.bob) == "You")
        let owner = Stage()
        try await owner.seed()
        await owner.model.load()
        #expect(owner.model.ledgers.first?.isCoordinator == true && owner.model.name(of: Self.bob) == "Bob")
    }

    @Test("An incomplete ledger shows no balance and can't send; a declared one is listed with none (D193)")
    func incomplete() async throws {
        let stage = Stage(me: Self.bob)
        try await stage.seed()
        // An entry whose predecessor nobody here has: the ledger is incomplete.
        let gap = CoinOutgoing.entry(CoinWire.Entry(seq: 3, prev: "unknown", epoch: 0, operation: .mint(to: CoinAccount(Self.bob), amount: 1)),
                                     ledger: Self.ledger)
        let event = try #require(CoinEvent.decoded(eventID: try EventID("$gap"), room: Self.room, sender: Self.alice, senderDevice: Self.device,
                                                   timestamp: 2, type: gap.type.rawValue, contentJSON: gap.contentJSON, isProven: true))
        try await stage.index.apply([.live([.coin(event)])])
        let hidden = try EventID("$hidden")
        // Declared in another chat: one this device can't read. A declared ledger in this chat would be hidden (D194: one per room).
        let other = try RoomID("!other:x.org")
        let envelope = CoinGenesisEnvelope(sender: Self.alice, isEncrypted: true, isDecrypted: false)
        stage.transport.setMarkers([
            CoinMarkerRead(room: other, stateKey: hidden.rawValue, sender: Self.alice,
                           contentJSON: CoinDiscoveryMarker.contentJSON(ledger: hidden), genesis: envelope),
            CoinMarkerRead(room: Self.room, stateKey: "$second", sender: Self.alice,
                           contentJSON: CoinDiscoveryMarker.contentJSON(ledger: try EventID("$second")), genesis: envelope),
        ])
        await stage.model.load()
        let ledger = try #require(stage.model.ledgers.first)
        #expect(ledger.state.status == .incomplete && ledger.myBalance == nil && !ledger.canSend && !ledger.isKnown)
        #expect(stage.model.declared.map(\.id) == [hidden] && stage.model.declared.first?.ledger.status == .declaredUnreadable)
        #expect(await !stage.model.send("1", to: "@carol:x.org", in: Self.ledger))
        #expect(stage.transport.sent.isEmpty)
    }

    @Test("Send checks the recipient and the amount before queueing an intent")
    func send() async throws {
        let stage = Stage(me: Self.bob)
        try await stage.seed()
        await stage.model.load()
        #expect(await !stage.model.send("1", to: "bob", in: Self.ledger))
        #expect(stage.model.actionError != nil)
        #expect(await !stage.model.send("10.01", to: Self.alice.rawValue, in: Self.ledger))
        #expect(await !stage.model.send("0", to: Self.alice.rawValue, in: Self.ledger))
        #expect(stage.transport.sent.isEmpty)
        #expect(await stage.model.send("2.5", to: " \(Self.alice.rawValue) ", in: Self.ledger))
        #expect(stage.model.actionError == nil)
        let intent = try #require(stage.transport.sent.last).event
        #expect(intent.type == .intent && intent.content["amount"] == .integer(250))
        #expect(await stage.model.burn("1", in: Self.ledger))
    }

    @Test("The coordinator adds points within the cap; a refused send shows the Coin wording")
    func mintAndErrors() async throws {
        let stage = Stage()
        try await stage.seed()
        await stage.model.load()
        #expect(await !stage.model.mint("90.01", to: "", in: Self.ledger))
        #expect(await stage.model.mint("90", to: "", in: Self.ledger))
        #expect(stage.transport.sent.last?.event.type == .settlement)
        #expect(await !stage.model.mint("1", to: Self.bob.rawValue, in: Self.ledger))  // the first is still in flight
        #expect(stage.model.actionError == HaloErrorCopy.message(for: .invalidInput("COIN_ENTRY_IN_FLIGHT"), during: .useCoin))
        // This chat has its points already (D194): a second kind is refused before anything is sent.
        #expect(await !stage.model.create(code: "MOON", name: "Moons", decimals: 0, cap: "", in: Self.room))
        #expect(stage.model.actionError == HaloErrorCopy.message(for: .invalidInput("COIN_ROOM_HAS_LEDGER"), during: .useCoin))
        stage.transport.failSends(with: .invalidInput("COIN_ROOM_NOT_ENCRYPTED"))
        #expect(await !stage.model.create(code: "pts", name: "Points", decimals: 0, cap: "", in: try RoomID("!plain:x.org")))
        #expect(stage.model.actionError == HaloErrorCopy.message(for: .invalidInput("COIN_ROOM_NOT_ENCRYPTED"), during: .useCoin))
    }

    @Test("Create checks the code, name and cap")
    func create() async throws {
        let stage = Stage()
        #expect(await !stage.model.create(code: "", name: "Points", decimals: 0, cap: "", in: Self.room))
        #expect(await !stage.model.create(code: "TOO-LONG", name: "Points", decimals: 0, cap: "", in: Self.room))
        #expect(await !stage.model.create(code: "PTS", name: " ", decimals: 0, cap: "", in: Self.room))
        #expect(await !stage.model.create(code: "PTS", name: "Points", decimals: 0, cap: "x", in: Self.room))
        #expect(stage.transport.sent.isEmpty)
        #expect(await stage.model.create(code: "pts", name: "Points", decimals: 2, cap: "50", in: Self.room))
        let genesis = try #require(stage.transport.sent.last).event
        #expect(genesis.type == .config && genesis.content["supply_cap"] == .integer(5_000))
    }
}
