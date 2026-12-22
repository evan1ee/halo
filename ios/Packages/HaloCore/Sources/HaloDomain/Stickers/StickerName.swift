import Foundation

/// What a sticker is called. Many packs name stickers by the picture's file name or a generated ID, which says nothing to a
/// person and is read out character by character by VoiceOver.
public enum StickerName {
    /// `body` when it is words someone wrote, without a picture's file extension; nil when it is empty or a generated ID.
    public static func readable(_ body: String) -> String? {
        var name = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if let dot = name.lastIndex(of: "."), ["png", "webp", "gif", "jpg", "jpeg"].contains(name[name.index(after: dot)...].lowercased()) {
            name = String(name[..<dot])
        }
        guard !name.isEmpty else { return nil }
        let plain = name.filter { $0 != "-" && $0 != "_" }
        // A UUID or hash: long, hexadecimal, with digits (so a long word such as "defaced" stays).
        let isGenerated = plain.count >= 16 && plain.allSatisfy(\.isHexDigit) && plain.contains(where: \.isNumber)
        return isGenerated ? nil : name
    }
}
