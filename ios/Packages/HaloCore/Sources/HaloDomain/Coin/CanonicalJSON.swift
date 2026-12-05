import Foundation
import HaloFoundation

/// RFC 8785 (JSON Canonicalization Scheme) restricted to the values Halo Coin uses (docs/coin/PROTOCOL.md §5, ADR-0032): objects,
/// arrays, strings, booleans, `null` and integers within ±(2^53 − 1), the range where an IEEE-754 double (RFC 8785's number model)
/// and Matrix canonical JSON are exact. The parser is strict and doesn't use `JSONSerialization`, whose number types differ between
/// Apple platforms and Linux: the same bytes must give the same value, and so the same hash, everywhere. Pure; works on Linux.
public enum CanonicalJSON {
    /// 2^53 − 1.
    public static let maximumInteger: Int64 = 9_007_199_254_740_991
    /// Nesting deeper than this is refused (Coin content is at most three levels deep).
    public static let maximumDepth = 32

    public indirect enum Value: Sendable, Hashable {
        case null
        case bool(Bool)
        case integer(Int64)
        case string(String)
        case array([Value])
        case object([String: Value])

        public subscript(key: String) -> Value? {
            if case .object(let members) = self { members[key] } else { nil }
        }

        public var string: String? { if case .string(let value) = self { value } else { nil } }
        public var integer: Int64? { if case .integer(let value) = self { value } else { nil } }
        public var object: [String: Value]? { if case .object(let members) = self { members } else { nil } }
        public var array: [Value]? { if case .array(let items) = self { items } else { nil } }
    }

    // MARK: Serialisation

    /// The canonical UTF-8 bytes of `value`: members sorted by the UTF-16 code units of their names, no whitespace, strings escaped
    /// as ECMAScript's `JSON.stringify` does, integers in plain decimal.
    public static func encode(_ value: Value) -> Data {
        var bytes: [UInt8] = []
        write(value, into: &bytes)
        return Data(bytes)
    }

    private static func write(_ value: Value, into bytes: inout [UInt8]) {
        switch value {
        case .null: bytes += Array("null".utf8)
        case .bool(let flag): bytes += Array((flag ? "true" : "false").utf8)
        case .integer(let number): bytes += Array(String(number).utf8)
        case .string(let text): writeString(text, into: &bytes)
        case .array(let items):
            bytes.append(UInt8(ascii: "["))
            for (index, item) in items.enumerated() {
                if index > 0 { bytes.append(UInt8(ascii: ",")) }
                write(item, into: &bytes)
            }
            bytes.append(UInt8(ascii: "]"))
        case .object(let members):
            bytes.append(UInt8(ascii: "{"))
            let keys = members.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
            for (index, key) in keys.enumerated() {
                if index > 0 { bytes.append(UInt8(ascii: ",")) }
                writeString(key, into: &bytes)
                bytes.append(UInt8(ascii: ":"))
                if let member = members[key] { write(member, into: &bytes) }
            }
            bytes.append(UInt8(ascii: "}"))
        }
    }

    private static let hexDigits = Array("0123456789abcdef".utf8)

    private static func writeString(_ text: String, into bytes: inout [UInt8]) {
        bytes.append(UInt8(ascii: "\""))
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x22: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "\"")]
            case 0x5C: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "\\")]
            case 0x08: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "b")]
            case 0x09: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "t")]
            case 0x0A: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "n")]
            case 0x0C: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "f")]
            case 0x0D: bytes += [UInt8(ascii: "\\"), UInt8(ascii: "r")]
            case 0x00..<0x20:
                let code = Int(scalar.value)
                bytes += Array("\\u00".utf8) + [hexDigits[code >> 4], hexDigits[code & 0xF]]
            default:
                bytes += Array(String(scalar).utf8)
            }
        }
        bytes.append(UInt8(ascii: "\""))
    }

    // MARK: Parsing

    /// Parses `data` strictly: one JSON value, no fractions or exponents, integers within ±(2^53 − 1), no duplicate member names,
    /// valid UTF-8, no lone surrogates, no trailing content.
    public static func parse(_ data: Data) throws(HaloError) -> Value {
        var parser = Parser(bytes: Array(data))
        let value = try parser.value(depth: 0)
        parser.skipWhitespace()
        guard parser.isAtEnd else { throw .invalidInput("JSON_TRAILING") }
        return value
    }

    private struct Parser {
        let bytes: [UInt8]
        var index = 0

        var isAtEnd: Bool { index >= bytes.count }

        mutating func skipWhitespace() {
            while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
        }

        mutating func value(depth: Int) throws(HaloError) -> Value {
            guard depth <= CanonicalJSON.maximumDepth else { throw .invalidInput("JSON_DEPTH") }
            skipWhitespace()
            guard index < bytes.count else { throw .invalidInput("JSON_END") }
            switch bytes[index] {
            case UInt8(ascii: "{"): return try object(depth: depth)
            case UInt8(ascii: "["): return try array(depth: depth)
            case UInt8(ascii: "\""): return .string(try string())
            case UInt8(ascii: "t"): try literal("true"); return .bool(true)
            case UInt8(ascii: "f"): try literal("false"); return .bool(false)
            case UInt8(ascii: "n"): try literal("null"); return .null
            default: return .integer(try integer())
            }
        }

        mutating func literal(_ word: String) throws(HaloError) {
            let expected = Array(word.utf8)
            guard index + expected.count <= bytes.count, Array(bytes[index..<index + expected.count]) == expected else {
                throw .invalidInput("JSON_LITERAL")
            }
            index += expected.count
        }

        mutating func object(depth: Int) throws(HaloError) -> Value {
            index += 1
            var members: [String: Value] = [:]
            skipWhitespace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "}") { index += 1; return .object(members) }
            while true {
                skipWhitespace()
                guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else { throw .invalidInput("JSON_KEY") }
                let key = try string()
                skipWhitespace()
                guard index < bytes.count, bytes[index] == UInt8(ascii: ":") else { throw .invalidInput("JSON_COLON") }
                index += 1
                let member = try value(depth: depth + 1)
                guard members.updateValue(member, forKey: key) == nil else { throw .invalidInput("JSON_DUPLICATE_KEY") }
                skipWhitespace()
                guard index < bytes.count else { throw .invalidInput("JSON_END") }
                if bytes[index] == UInt8(ascii: ",") { index += 1; continue }
                guard bytes[index] == UInt8(ascii: "}") else { throw .invalidInput("JSON_OBJECT") }
                index += 1
                return .object(members)
            }
        }

        mutating func array(depth: Int) throws(HaloError) -> Value {
            index += 1
            var items: [Value] = []
            skipWhitespace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "]") { index += 1; return .array(items) }
            while true {
                items.append(try value(depth: depth + 1))
                skipWhitespace()
                guard index < bytes.count else { throw .invalidInput("JSON_END") }
                if bytes[index] == UInt8(ascii: ",") { index += 1; continue }
                guard bytes[index] == UInt8(ascii: "]") else { throw .invalidInput("JSON_ARRAY") }
                index += 1
                return .array(items)
            }
        }

        mutating func integer() throws(HaloError) -> Int64 {
            let start = index
            if index < bytes.count, bytes[index] == UInt8(ascii: "-") { index += 1 }
            let digitsStart = index
            while index < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) { index += 1 }
            let digits = index - digitsStart
            guard digits > 0 else { throw .invalidInput("JSON_VALUE") }
            guard digits == 1 || bytes[digitsStart] != UInt8(ascii: "0") else { throw .invalidInput("JSON_LEADING_ZERO") }
            if index < bytes.count, [UInt8(ascii: "."), UInt8(ascii: "e"), UInt8(ascii: "E")].contains(bytes[index]) {
                throw .invalidInput("JSON_NOT_INTEGER")
            }
            // At most 16 digits fit below 2^53; more is out of range before any arithmetic can overflow.
            guard digits <= 16, let number = Int64(String(decoding: bytes[start..<index], as: UTF8.self)),
                  abs(number) <= CanonicalJSON.maximumInteger
            else { throw .invalidInput("JSON_INTEGER_RANGE") }
            return number == 0 ? 0 : number  // "-0" is 0
        }

        mutating func string() throws(HaloError) -> String {
            index += 1  // opening quote
            var scalars = String.UnicodeScalarView()
            var raw: [UInt8] = []
            func flush() throws(HaloError) {
                guard !raw.isEmpty else { return }
                guard let text = String(validating: raw, as: UTF8.self) else { throw .invalidInput("JSON_UTF8") }
                scalars.append(contentsOf: text.unicodeScalars)
                raw.removeAll()
            }
            while true {
                guard index < bytes.count else { throw .invalidInput("JSON_END") }
                let byte = bytes[index]
                switch byte {
                case UInt8(ascii: "\""):
                    index += 1
                    try flush()
                    return String(scalars)
                case UInt8(ascii: "\\"):
                    try flush()
                    index += 1
                    guard index < bytes.count else { throw .invalidInput("JSON_END") }
                    let escape = bytes[index]
                    index += 1
                    switch escape {
                    case UInt8(ascii: "\""): scalars.append("\"")
                    case UInt8(ascii: "\\"): scalars.append("\\")
                    case UInt8(ascii: "/"): scalars.append("/")
                    case UInt8(ascii: "b"): scalars.append("\u{08}")
                    case UInt8(ascii: "f"): scalars.append("\u{0C}")
                    case UInt8(ascii: "n"): scalars.append("\n")
                    case UInt8(ascii: "r"): scalars.append("\r")
                    case UInt8(ascii: "t"): scalars.append("\t")
                    case UInt8(ascii: "u"): scalars.append(try unicodeEscape())
                    default: throw .invalidInput("JSON_ESCAPE")
                    }
                case 0x00..<0x20:
                    throw .invalidInput("JSON_CONTROL")
                default:
                    raw.append(byte)
                    index += 1
                }
            }
        }

        mutating func hexQuad() throws(HaloError) -> UInt32 {
            guard index + 4 <= bytes.count else { throw .invalidInput("JSON_ESCAPE") }
            var value: UInt32 = 0
            for byte in bytes[index..<index + 4] {
                let digit: UInt32
                switch byte {
                case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = UInt32(byte - UInt8(ascii: "0"))
                case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = UInt32(byte - UInt8(ascii: "a") + 10)
                case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = UInt32(byte - UInt8(ascii: "A") + 10)
                default: throw .invalidInput("JSON_ESCAPE")
                }
                value = value << 4 | digit
            }
            index += 4
            return value
        }

        /// `\uXXXX`, joining a surrogate pair; a lone surrogate is refused (no Swift string can hold one, so it couldn't round-trip).
        mutating func unicodeEscape() throws(HaloError) -> Unicode.Scalar {
            let first = try hexQuad()
            if (0xD800...0xDBFF).contains(first) {
                guard index + 2 <= bytes.count, bytes[index] == UInt8(ascii: "\\"), bytes[index + 1] == UInt8(ascii: "u") else {
                    throw .invalidInput("JSON_SURROGATE")
                }
                index += 2
                let second = try hexQuad()
                guard (0xDC00...0xDFFF).contains(second),
                      let scalar = Unicode.Scalar(0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00))
                else { throw .invalidInput("JSON_SURROGATE") }
                return scalar
            }
            guard let scalar = Unicode.Scalar(first) else { throw .invalidInput("JSON_SURROGATE") }
            return scalar
        }
    }
}
