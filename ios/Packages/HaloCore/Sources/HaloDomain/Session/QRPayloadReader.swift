import Foundation

/// Reads the bytes out of a QR code's error-corrected data (ISO/IEC 18004, 7.4). A sign-in code holds raw bytes, which the camera's
/// text value drops or changes, so the segments are read here.
public enum QRPayloadReader {
    /// The code's contents, or `nil` when the data is damaged or uses a mode a sign-in code never has (Kanji, linked codes).
    public static func bytes(payload: Data, version: Int) -> Data? {
        guard (1...40).contains(version) else { return nil }
        var bits = Bits(data: [UInt8](payload))
        var result = Data()
        // Fewer than four bits left means the data fills the code and has no terminator.
        while bits.remaining >= 4 {
            guard let mode = bits.read(4) else { return nil }
            switch mode {
            case 0: return result
            case 1:
                guard let count = bits.read(version < 10 ? 10 : version < 27 ? 12 : 14), readDigits(count, &bits, &result) else { return nil }
            case 2:
                guard let count = bits.read(version < 10 ? 9 : version < 27 ? 11 : 13), readAlphanumeric(count, &bits, &result) else { return nil }
            case 4:
                guard let count = bits.read(version < 10 ? 8 : 16), bits.remaining >= count * 8 else { return nil }
                for _ in 0..<count { bits.read(8).map { result.append(UInt8($0)) } }
            case 7:
                guard skipCharacterSet(&bits) else { return nil }
            default: return nil
            }
        }
        return result
    }

    private static func readDigits(_ count: Int, _ bits: inout Bits, _ result: inout Data) -> Bool {
        var left = count
        while left > 0 {
            let size = min(left, 3)
            guard let value = bits.read([4, 7, 10][size - 1]), value < [10, 100, 1000][size - 1] else { return false }
            let text = String(value)
            result.append(contentsOf: Data((String(repeating: "0", count: size - text.count) + text).utf8))
            left -= size
        }
        return true
    }

    private static let alphanumeric = [UInt8]("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:".utf8)

    private static func readAlphanumeric(_ count: Int, _ bits: inout Bits, _ result: inout Data) -> Bool {
        var left = count
        while left > 0 {
            if left == 1 {
                guard let value = bits.read(6), value < 45 else { return false }
                result.append(alphanumeric[value])
                return true
            }
            guard let value = bits.read(11), value < 45 * 45 else { return false }
            result.append(alphanumeric[value / 45])
            result.append(alphanumeric[value % 45])
            left -= 2
        }
        return true
    }

    /// The character set only matters for text; the bytes are wanted as they are.
    private static func skipCharacterSet(_ bits: inout Bits) -> Bool {
        guard let first = bits.read(8) else { return false }
        if first & 0x80 == 0 { return true }
        if first & 0xC0 == 0x80 { return bits.read(8) != nil }
        if first & 0xE0 == 0xC0 { return bits.read(16) != nil }
        return false
    }

    private struct Bits {
        let data: [UInt8]
        var position = 0
        var remaining: Int { data.count * 8 - position }

        mutating func read(_ count: Int) -> Int? {
            guard remaining >= count else { return nil }
            var value = 0
            for _ in 0..<count {
                value = value << 1 | Int(data[position / 8] >> (7 - position % 8) & 1)
                position += 1
            }
            return value
        }
    }
}
