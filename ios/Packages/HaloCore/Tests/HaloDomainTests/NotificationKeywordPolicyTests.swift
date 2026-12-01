import Testing

@testable import HaloDomain

@Suite("NotificationKeywordPolicy")
struct NotificationKeywordPolicyTests {
    @Test("Surrounding white space is removed")
    func trims() {
        #expect(NotificationKeywordPolicy.check("  Halo \n", existing: []) == .success("Halo"))
        #expect(NotificationKeywordPolicy.check("two words", existing: []) == .success("two words"))
    }

    @Test("What can't be a keyword")
    func refuses() {
        #expect(NotificationKeywordPolicy.check(" \t", existing: []) == .failure(.empty))
        #expect(NotificationKeywordPolicy.check(String(repeating: "x", count: 65), existing: []) == .failure(.tooLong))
        #expect(NotificationKeywordPolicy.check(String(repeating: "x", count: 64), existing: []) == .success(String(repeating: "x", count: 64)))
        #expect(NotificationKeywordPolicy.check("a*", existing: []) == .failure(.wildcard))
        #expect(NotificationKeywordPolicy.check("a?b", existing: []) == .failure(.wildcard))
    }

    @Test("A keyword already there, in any capitals, is a duplicate")
    func duplicates() {
        #expect(NotificationKeywordPolicy.check("HALO", existing: ["halo"]) == .failure(.duplicate))
        #expect(NotificationKeywordPolicy.check("Halo2", existing: ["halo"]) == .success("Halo2"))
    }

    @Test("The list has a limit")
    func limit() {
        let full = (0..<NotificationKeywordPolicy.maximumCount).map { "w\($0)" }
        #expect(NotificationKeywordPolicy.check("new", existing: full) == .failure(.tooMany))
        #expect(NotificationKeywordPolicy.check("new", existing: Array(full.dropLast())) == .success("new"))
    }
}
