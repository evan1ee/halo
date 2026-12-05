import Foundation
import HaloDomain
import HaloFoundation
import Testing

/// RFC 8785 subset (docs/coin/PROTOCOL.md §5): the same value must give the same bytes on every platform, and anything outside the
/// subset must be refused rather than approximated.
@Suite("Coin canonical JSON (M27-1)")
struct CoinCanonicalJSONTests {
    func canonical(_ json: String) throws -> String {
        String(decoding: CanonicalJSON.encode(try CanonicalJSON.parse(Data(json.utf8))), as: UTF8.self)
    }

    func refuses(_ json: String) -> Bool {
        (try? CanonicalJSON.parse(Data(json.utf8))) == nil
    }

    @Test("Members are sorted by UTF-16 code units (RFC 8785 §3.2.3 example)")
    func sortsByUTF16() throws {
        let input = #"{"€":"Euro Sign","\r":"Carriage Return","דּ":"Hebrew Letter Dalet With Dagesh","1":"One","😀":"Emoji: Grinning Face","\u0080":"Control","ö":"Latin Small Letter O With Diaeresis"}"#
        let output = try canonical(input)
        let keys = ["\r", "1", "\u{80}", "ö", "€", "😀", "דּ"]
        var expected = "{"
        for (index, key) in keys.enumerated() {
            if index > 0 { expected += "," }
            let escapedKey = key == "\r" ? "\\r" : key
            let value = [
                "\r": "Carriage Return", "1": "One", "\u{80}": "Control", "ö": "Latin Small Letter O With Diaeresis",
                "€": "Euro Sign", "😀": "Emoji: Grinning Face", "דּ": "Hebrew Letter Dalet With Dagesh",
            ][key] ?? ""
            expected += "\"\(escapedKey)\":\"\(value)\""
        }
        expected += "}"
        #expect(output == expected)
        // By Unicode scalar value דּ (U+FB33) would come before 😀 (U+1F600); by UTF-16 it comes after (D83D < FB33).
        #expect(output.range(of: "😀")?.lowerBound ?? output.endIndex < output.range(of: "דּ")?.lowerBound ?? output.startIndex)
    }

    @Test("Strings are escaped like ECMAScript JSON.stringify (RFC 8785 §3.2.2.2 example)")
    func escapesStrings() throws {
        let input = #"{"string":"\u20ac$\u000F\u000aA'B\u0022\u005c\\\"\/"}"#
        #expect(try canonical(input) == #"{"string":"€$\u000f\nA'B\"\\\\\"/"}"#)
        #expect(try canonical(#"["\b\f\t\r\n\u0001\u001f\u007f "]"#) == "[\"\\b\\f\\t\\r\\n\\u0001\\u001f\u{7f}\u{2028}\"]")
    }

    @Test("Literals, integers, nesting and whitespace")
    func valuesAndWhitespace() throws {
        #expect(try canonical(" { \"b\" : [ true , false , null ] ,\n\t\"a\" : -12 } ") == #"{"a":-12,"b":[true,false,null]}"#)
        #expect(try canonical("[9007199254740991,-9007199254740991,0,-0]") == "[9007199254740991,-9007199254740991,0,0]")
        #expect(try canonical("{}") == "{}")
        #expect(try canonical("[]") == "[]")
        #expect(try canonical(#""""#) == #""""#)
    }

    @Test("Anything outside the subset is refused", arguments: [
        "1.0", "1e3", "1E3", "-1.5", "9007199254740992", "-9007199254740992", "12345678901234567890", "01", "-", "+1",
        #"{"a":1,"a":2}"#, #""\ud800""#, #""\udc00x""#, "\"a\u{01}b\"", #"{"a":1} x"#, "[1,]", "{,}", #"{"a"}"#, "tru", "nul",
        #""\x""#, #""\u12g4""#, "", "[", #"{"a":1"#,
    ])
    func refusesOutsideSubset(_ json: String) {
        #expect(refuses(json))
    }

    @Test("Invalid UTF-8 and excessive depth are refused")
    func refusesBytesAndDepth() {
        #expect((try? CanonicalJSON.parse(Data([0x22, 0xC3, 0x28, 0x22]))) == nil)
        let deep = String(repeating: "[", count: 40) + String(repeating: "]", count: 40)
        #expect(refuses(deep))
        let fine = String(repeating: "[", count: 30) + String(repeating: "]", count: 30)
        #expect(!refuses(fine))
    }

    @Test("Parsing the canonical form gives the same value back (200 random values)")
    func roundTrips() throws {
        var random = SeededRandomNumberGenerator(seed: 8785)
        for _ in 0..<200 {
            let value = Self.randomValue(depth: 0, using: &random)
            let encoded = CanonicalJSON.encode(value)
            let parsed = try CanonicalJSON.parse(encoded)
            #expect(parsed == value)
            #expect(CanonicalJSON.encode(parsed) == encoded)
        }
    }

    static func randomValue(depth: Int, using random: inout SeededRandomNumberGenerator) -> CanonicalJSON.Value {
        let pick = depth > 3 ? Int.random(in: 0..<4, using: &random) : Int.random(in: 0..<6, using: &random)
        let alphabet: [Character] = ["a", "Z", "0", " ", "\"", "\\", "\n", "\u{01}", "é", "€", "😀", "דּ", "\u{2028}", "/"]
        func text() -> String { String((0..<Int.random(in: 0..<6, using: &random)).map { _ in alphabet.randomElement(using: &random) ?? "a" }) }
        switch pick {
        case 0: return .null
        case 1: return .bool(Bool.random(using: &random))
        case 2: return .integer(Int64.random(in: -CanonicalJSON.maximumInteger...CanonicalJSON.maximumInteger, using: &random))
        case 3: return .string(text())
        case 4: return .array((0..<Int.random(in: 0..<4, using: &random)).map { _ in randomValue(depth: depth + 1, using: &random) })
        default:
            var members: [String: CanonicalJSON.Value] = [:]
            for _ in 0..<Int.random(in: 0..<4, using: &random) { members[text()] = randomValue(depth: depth + 1, using: &random) }
            return .object(members)
        }
    }
}
