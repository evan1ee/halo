import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import HaloCardRendering

@Suite("Card face model and action plan (CARDS FR-C4)")
struct CardFaceAndActionTests {
    let alice = CardFixtures.alice, bob = CardFixtures.bob
    let now: Int64 = 1_000_000
    func name(_ user: UserID) -> String { user == alice ? "Alex" : "Sam" }

    func state(_ steps: [(CardModule.Op, UserID)]) throws -> CardModule.State {
        try CardFixtures.state(steps: steps.enumerated().map { ($1.0, $1.1, 600_000 + Int64($0) * 1_000) })
    }

    func plan(_ state: CardModule.State, as user: UserID) -> [CardActionPlan.Item] {
        CardActionPlan(state: state, me: user, at: now, name: name).items
    }

    @Test("issued: the recipient accepts or declines, the issuer withdraws, a third person sees nothing")
    func issued() throws {
        let card = try state([])
        #expect(plan(card, as: bob) == [.operation(.accept, .primary), .operation(.reject, .destructive)])
        #expect(plan(card, as: alice) == [.operation(.cancel, .destructive)])
        #expect(plan(card, as: try UserID("@carol:x.org")).isEmpty)
    }

    @Test("accepted: redeem and View in Collection for the recipient, a status line for the issuer")
    func accepted() throws {
        let card = try state([(.accept, bob)])
        #expect(plan(card, as: bob) == [.operation(.redeem, .primary), .viewInCollection])
        #expect(plan(card, as: alice) == [.status("Accepted")])
    }

    @Test("redeemed and fulfilled: who waits for whom")
    func redeemedAndFulfilled() throws {
        let redeemed = try state([(.accept, bob), (.redeem, bob)])
        #expect(plan(redeemed, as: bob) == [.status("Waiting for Alex")])
        #expect(plan(redeemed, as: alice) == [.operation(.fulfill, .primary)])
        let fulfilled = try state([(.accept, bob), (.redeem, bob), (.fulfill, alice)])
        #expect(plan(fulfilled, as: bob) == [.operation(.confirm, .primary), .operation(.dispute, .secondary)])
        #expect(plan(fulfilled, as: alice) == [.status("Waiting for Sam")])
    }

    @Test("completed: Used and History for both; declined and withdrawn: nothing")
    func finished() throws {
        let used = try state([(.accept, bob), (.redeem, bob), (.fulfill, alice), (.confirm, bob)])
        for user in [alice, bob] { #expect(plan(used, as: user) == [.status("Used"), .history]) }
        #expect(plan(try state([(.reject, bob)]), as: bob).isEmpty)
        #expect(plan(try state([(.cancel, alice)]), as: alice).isEmpty)
    }

    @Test("an expired card offers nothing")
    func expired() throws {
        let card = try CardFixtures.state(root: try CardFixtures.root(expiresAt: 700_000))
        #expect(CardActionPlan(state: card, me: bob, at: now, name: name).isEmpty)
        #expect(CardFaceModel(state: card, at: now, name: name).status == .expired)
    }

    @Test("every offered operation is one the domain allows (no decorative buttons)")
    func matchesDomain() throws {
        let chains: [[(CardModule.Op, UserID)]] = [[], [(.accept, bob)], [(.accept, bob), (.redeem, bob)],
                                                    [(.accept, bob), (.redeem, bob), (.fulfill, alice)]]
        for chain in chains {
            let card = try state(chain)
            for user in [alice, bob] {
                let offered = plan(card, as: user).compactMap { item -> CardModule.Op? in
                    if case .operation(let op, _) = item { op } else { nil }
                }
                #expect(offered == card.allowedOperations(for: user, at: now))
            }
        }
    }

    @Test("notes and confirmations are asked for the right steps")
    func asking() {
        #expect(Set(CardModule.Op.allCases.filter(CardActionPlan.asksForNote)) == [.redeem, .fulfill, .dispute])
        #expect(Set(CardModule.Op.allCases.filter(CardActionPlan.asksToConfirm)) == [.reject, .cancel])
    }

    @Test("the face: waiting names, from/to, expiry line and one spoken label")
    func face() throws {
        let redeemed = CardFaceModel(state: try state([(.accept, bob), (.redeem, bob)]), at: now, name: name)
        #expect(redeemed.waitingFor == "Alex" && redeemed.fromTo.contains("Alex") && redeemed.fromTo.contains("Sam"))
        #expect(redeemed.accessibilityLabel.contains("Breakfast in bed") && redeemed.accessibilityLabel.contains("Waiting for Alex"))
        let fulfilled = CardFaceModel(state: try state([(.accept, bob), (.redeem, bob), (.fulfill, alice)]), at: now, name: name)
        #expect(fulfilled.waitingFor == "Sam" && fulfilled.expiryLine == nil)
        let expiring = CardFaceModel(state: try CardFixtures.state(root: try CardFixtures.root(expiresAt: 2_000_000)), at: now, name: name)
        #expect(expiring.expiryLine?.hasPrefix("Expires") == true)
        #expect(expiring.artwork == .sunrise && expiring.emoji == "🥞")
    }

    @Test("an unknown artwork and category draw as the default")
    func unknownArt() throws {
        let card = try CardFixtures.state(root: try CardFixtures.root(category: .mystery, artwork: "new-from-2030"))
        #expect(CardFaceModel(state: card, at: now, name: name).artwork == CardArtwork.defaultArtwork(for: .mystery))
    }

    @Test("names: You for me, a shown name, else the part of the ID before the colon")
    func names() {
        #expect(CardText.name(of: alice, me: alice, shown: "Alex") == "You")
        #expect(CardText.name(of: bob, me: alice, shown: "Sam") == "Sam")
        #expect(CardText.name(of: bob, me: alice, shown: nil) == "bob")
    }
}
