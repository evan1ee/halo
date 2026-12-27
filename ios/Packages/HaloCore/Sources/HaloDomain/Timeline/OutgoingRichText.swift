import Foundation
import HaloFoundation

/// One MSC2545 custom inline emoji available in the composer (`:shortcode:` → `<img data-mx-emoticon src="mxc://...">`).
public struct CustomEmoticon: Sendable, Equatable, Hashable, Identifiable {
    public let shortcode: String
    public let mxcURL: String
    public let image: MediaRef?

    public var id: String { "\(shortcode)|\(mxcURL)" }
    public var token: String { ":\(shortcode):" }

    public init(shortcode: String, mxcURL: String, image: MediaRef? = nil) {
        self.shortcode = shortcode
        self.mxcURL = mxcURL
        self.image = image
    }
}

/// Formatted outgoing message produced from composer text, mentions, and custom inline emoji.
public struct OutgoingMessageFormat: Sendable, Equatable {
    public let isEmote: Bool
    public let plainBody: String
    public let htmlBody: String?
    public let mentionedUsers: [UserID]

    public init(isEmote: Bool, plainBody: String, htmlBody: String?, mentionedUsers: [UserID]) {
        self.isEmote = isEmote
        self.plainBody = plainBody
        self.htmlBody = htmlBody
        self.mentionedUsers = mentionedUsers
    }
}

/// Pure linear formatter for `/me` emotes, `||spoiler||` / `||reason|spoiler||`, `@mentions`, and `:shortcode:` custom emoji.
public enum OutgoingRichText {
    public static func format(
        _ raw: String,
        mentions: [Mention] = [],
        emoticons: [CustomEmoticon] = []
    ) -> OutgoingMessageFormat {
        var isEmote = false
        var working = raw
        if raw.hasPrefix("/me ") {
            let remainder = raw.dropFirst(4)
            if !remainder.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                isEmote = true
                working = String(remainder.drop(while: { $0 == " " }))
            }
        }

        // Only valid shortcodes pointing at Matrix `mxc://` media are eligible; never emit remote HTTP image tags.
        var emoticonMap: [String: CustomEmoticon] = [:]
        for emoticon in emoticons where isSafeEmoticon(emoticon) {
            if emoticonMap[emoticon.shortcode] == nil {
                emoticonMap[emoticon.shortcode] = emoticon
            }
        }

        let candidates = mentions.sorted { $0.name.count > $1.name.count }
        var state = FormatState(mentionCandidates: candidates, emoticonMap: emoticonMap)
        let rendered = state.renderSegment(working, allowSpoilers: true)

        return OutgoingMessageFormat(
            isEmote: isEmote,
            plainBody: rendered.plain,
            htmlBody: state.emittedRichHTML ? rendered.html : nil,
            mentionedUsers: state.mentionedUsers
        )
    }

    private static func isSafeEmoticon(_ emoticon: CustomEmoticon) -> Bool {
        guard ShortcodeRules.isValid(emoticon.shortcode),
              emoticon.mxcURL.hasPrefix("mxc://"),
              emoticon.mxcURL.count > 6,
              emoticon.mxcURL.count <= 512,
              !emoticon.mxcURL.contains(where: \.isWhitespace),
              !emoticon.mxcURL.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
        else { return false }
        return true
    }

    private struct FormatState {
        let mentionCandidates: [Mention]
        let emoticonMap: [String: CustomEmoticon]
        var mentionedUsers: [UserID] = []
        var emittedRichHTML = false

        mutating func renderSegment(_ text: String, allowSpoilers: Bool) -> (plain: String, html: String) {
            var plain = ""
            var html = ""
            var plainBuffer = ""

            func flushPlainBuffer() {
                guard !plainBuffer.isEmpty else { return }
                plain += plainBuffer
                html += renderSafeInlineHTML(plainBuffer)
                plainBuffer.removeAll(keepingCapacity: true)
            }

            var index = text.startIndex
            while index < text.endIndex {
                // Backtick inline code spans are emitted verbatim without parsing spoilers, mentions, or shortcodes.
                if text[index] == "`",
                   let close = text[text.index(after: index)...].firstIndex(of: "`"),
                   close > text.index(after: index) {
                    let end = text.index(after: close)
                    plainBuffer += String(text[index..<end])
                    index = end
                    continue
                }

                // Spoilers: `||secret||` or `||reason|secret||` (unclosed `||` stays literal).
                if allowSpoilers,
                   text[index...].hasPrefix("||"),
                   let afterOpen = text.index(index, offsetBy: 2, limitedBy: text.endIndex),
                   let closeRange = findClosingSpoiler(in: text, from: afterOpen) {
                    let rawInner = String(text[afterOpen..<closeRange.lowerBound])
                    if !rawInner.isEmpty {
                        flushPlainBuffer()
                        emittedRichHTML = true
                        let (reason, bodyText) = splitSpoilerReason(rawInner)
                        let innerRendered = renderSegment(bodyText, allowSpoilers: false)
                        if let reason {
                            plain += "[Spoiler: \(reason)]"  // l10n:exempt: Matrix spoiler plain-text fallback sent on the wire
                            html += "<span data-mx-spoiler=\"\(MentionFormatter.htmlEscape(reason))\">\(innerRendered.html)</span>"  // l10n:exempt: Matrix spoiler markup
                        } else {
                            plain += "[Spoiler]"  // l10n:exempt: Matrix spoiler plain-text fallback sent on the wire
                            html += "<span data-mx-spoiler>\(innerRendered.html)</span>"  // l10n:exempt: Matrix spoiler markup
                        }
                        index = closeRange.upperBound
                        continue
                    }
                }

                // Mentions: longest `@name` match not followed by a letter or digit.
                if text[index] == "@",
                   let (mention, end) = matchMention(in: text, at: index) {
                    flushPlainBuffer()
                    emittedRichHTML = true
                    plain += "@\(mention.name)"
                    html += "<a href=\"https://matrix.to/#/\(MentionFormatter.link(mention.user))\">@\(MentionFormatter.htmlEscape(mention.name))</a>"  // l10n:exempt: Matrix mention markup
                    if !mentionedUsers.contains(mention.user) {
                        mentionedUsers.append(mention.user)
                    }
                    index = end
                    continue
                }

                // Custom inline emoticons: `:shortcode:`.
                if text[index] == ":",
                   !emoticonMap.isEmpty,
                   let (emoticon, end) = matchEmoticon(in: text, at: index) {
                    flushPlainBuffer()
                    emittedRichHTML = true
                    let escapedCode = MentionFormatter.htmlEscape(emoticon.shortcode)
                    let escapedMXC = MentionFormatter.htmlEscape(emoticon.mxcURL)
                    plain += ":\(emoticon.shortcode):"
                    html += "<img data-mx-emoticon src=\"\(escapedMXC)\" alt=\":\(escapedCode):\" title=\":\(escapedCode):\" height=\"32\">"  // l10n:exempt: Matrix emoticon markup
                    index = end
                    continue
                }

                plainBuffer.append(text[index])
                index = text.index(after: index)
            }

            flushPlainBuffer()
            return (plain, html)
        }

        private func findClosingSpoiler(in text: String, from start: String.Index) -> Range<String.Index>? {
            var i = start
            while i < text.endIndex {
                if text[i] == "`",
                   let close = text[text.index(after: i)...].firstIndex(of: "`"),
                   close > text.index(after: i) {
                    i = text.index(after: close)
                    continue
                }
                if text[i...].hasPrefix("||") {
                    guard let upper = text.index(i, offsetBy: 2, limitedBy: text.endIndex) else { return nil }
                    return i..<upper
                }
                i = text.index(after: i)
            }
            return nil
        }

        private func splitSpoilerReason(_ inner: String) -> (reason: String?, content: String) {
            guard let pipe = inner.firstIndex(of: "|") else { return (nil, inner) }
            let rawReason = inner[..<pipe]
            let rest = inner[inner.index(after: pipe)...]
            guard !rawReason.contains("\n") else { return (nil, inner) }
            let reason = rawReason.trimmingCharacters(in: .whitespaces)
            guard !reason.isEmpty, !rest.isEmpty else { return (nil, inner) }
            return (reason, String(rest))
        }

        private func matchMention(in text: String, at index: String.Index) -> (Mention, String.Index)? {
            let rest = text[text.index(after: index)...]
            for mention in mentionCandidates where rest.hasPrefix(mention.name) {
                let end = rest.index(rest.startIndex, offsetBy: mention.name.count)
                if end < rest.endIndex, rest[end].isLetter || rest[end].isNumber { continue }
                return (mention, end)
            }
            return nil
        }

        private func matchEmoticon(in text: String, at index: String.Index) -> (CustomEmoticon, String.Index)? {
            let start = text.index(after: index)
            guard start < text.endIndex, let close = text[start...].firstIndex(of: ":") else { return nil }
            let code = String(text[start..<close])
            guard !code.isEmpty, code.count <= 100, let emoticon = emoticonMap[code] else { return nil }
            return (emoticon, text.index(after: close))
        }

        private func renderSafeInlineHTML(_ raw: String) -> String {
            let escaped = MentionFormatter.htmlEscape(raw)
            var out = ""
            var i = escaped.startIndex
            while i < escaped.endIndex {
                if escaped[i] == "\n" {
                    out += "<br/>"
                    i = escaped.index(after: i)
                } else if escaped[i] == "`",
                          let close = escaped[escaped.index(after: i)...].firstIndex(of: "`"),
                          close > escaped.index(after: i) {
                    out += "<code>\(escaped[escaped.index(after: i)..<close])</code>"
                    i = escaped.index(after: close)
                } else if escaped[i...].hasPrefix("**") {
                    let start = escaped.index(i, offsetBy: 2)
                    if let close = escaped[start...].range(of: "**"), close.lowerBound > start {
                        out += "<strong>\(escaped[start..<close.lowerBound])</strong>"
                        i = close.upperBound
                    } else {
                        out.append(escaped[i])
                        i = escaped.index(after: i)
                    }
                } else {
                    out.append(escaped[i])
                    i = escaped.index(after: i)
                }
            }
            return out
        }
    }
}
