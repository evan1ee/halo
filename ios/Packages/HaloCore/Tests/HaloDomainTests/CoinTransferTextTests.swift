import HaloDomain
import HaloFoundation
import Testing

@Suite("Points notice text")
struct CoinTransferTextTests {
    @Test("the text other clients see can be read back; anything else is left alone")
    func roundTrip() throws {
        let notice = CoinTransferModule.Notice(
            ledger: try EventID("$l"), seq: 1, hash: "", from: try UserID("@a:x.org"), to: try UserID("@b:x.org"), amount: 1_250, code: "PTS", decimals: 2)
        let stated = try #require(CoinTransferModule.stated(in: CoinTransferModule.fallback(notice)))
        #expect(stated.from.rawValue == "@a:x.org" && stated.to.rawValue == "@b:x.org" && stated.amount.hasSuffix(" PTS"))
        #expect(CoinTransferModule.stated(in: "🪙 @a:x.org sent @b:x.org lots PTS") == nil)
        #expect(CoinTransferModule.stated(in: "🪙 Ann sent Bob 30 PTS") == nil)
        #expect(CoinTransferModule.stated(in: "hello") == nil)
    }
}
