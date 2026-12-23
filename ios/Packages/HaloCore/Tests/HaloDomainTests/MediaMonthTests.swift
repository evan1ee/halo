import Foundation
import HaloDomain
import Testing

@Suite("Media by month")
struct MediaMonthTests {
    @Test("items keep their order inside their calendar month, and months the order they first appear in")
    func grouping() {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let january = 1_767_225_600.0  // 1 Jan 2026, 00:00 UTC
        let months = MediaMonth.group([january + 60, january, january - 60], calendar: utc) { Date(timeIntervalSince1970: $0) }
        #expect(months.map(\.id) == ["2026-01", "2025-12"])
        #expect(months.map(\.items) == [[january + 60, january], [january - 60]])
        #expect(MediaMonth.group([Double](), calendar: utc) { Date(timeIntervalSince1970: $0) }.isEmpty)
    }
}
