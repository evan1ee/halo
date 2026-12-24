import HaloFoundation
import Testing
@testable import HaloDomain

@Suite("Where a person stands in a ledger")
struct LedgerStandingTests {
    private let a: UserID, b: UserID, c: UserID

    init() throws {
        a = try UserID("@a:x.org")
        b = try UserID("@b:x.org")
        c = try UserID("@c:x.org")
    }

    @Test("owed, owing one person, owing several, square and settled")
    func standings() {
        #expect(LedgerModule.standing(of: a, balances: [a: 150, b: -150]) == .owed(150))
        #expect(LedgerModule.standing(of: b, balances: [a: 150, b: -150]) == .owes(150, to: a))
        #expect(LedgerModule.standing(of: c, balances: [a: 100, b: 100, c: -200]) == .owes(200, to: nil))
        #expect(LedgerModule.standing(of: c, balances: [a: 150, b: -150]) == .square)
        #expect(LedgerModule.standing(of: a, balances: [:]) == .settled)
    }
}
