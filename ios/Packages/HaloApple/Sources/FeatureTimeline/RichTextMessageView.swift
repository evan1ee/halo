#if canImport(SwiftUI)
import HaloBotRendering
import HaloDesignSystem
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Renders a structured Matrix HTML message (`RichTextDocument`: fenced code blocks with copy, tap-to-reveal spoilers,
/// MSC2545 inline custom emoji, safe bounded tables, nested lists, headings, and blockquotes).
struct RichTextMessageView: View {
    let document: RichTextDocument
    let isOwn: Bool
    /// Optional initial revealed spoiler indices, used by snapshot tests to render both hidden and revealed states.
    var initiallyRevealedSpoilers: Set<String> = []
    /// Optional loader for authenticated `mxc://` custom inline emoticons.
    var loadEmoticon: (@MainActor (String) async -> Data?)?

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            ForEach(Array(document.blocks.enumerated()), id: \.offset) { blockIndex, block in
                blockView(block, blockIndex: blockIndex)
            }
        }
        .accessibilityIdentifier("rich-text-message")
    }

    @ViewBuilder
    private func blockView(_ block: RichTextDocument.Block, blockIndex: Int) -> some View {
        switch block {
        case .text(let segments):
            InlineSegmentsView(
                segments: segments,
                idPrefix: "b\(blockIndex)",
                initiallyRevealed: initiallyRevealedSpoilers,
                loadEmoticon: loadEmoticon
            )
        case .heading(let level, let segments):
            InlineSegmentsView(
                segments: segments,
                idPrefix: "h\(blockIndex)",
                initiallyRevealed: initiallyRevealedSpoilers,
                loadEmoticon: loadEmoticon
            )
            .font(level <= 2 ? HaloTypography.headline : HaloTypography.bodyEmphasis)
        case .codeBlock(let language, let code):
            CodeBlockView(language: language, code: code)
        case .quote(let segments):
            HStack(alignment: .top, spacing: HaloSpacing.s) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(HaloBubbleAccentInk().opacity(0.6))
                    .frame(width: 3)
                InlineSegmentsView(
                    segments: segments,
                    idPrefix: "q\(blockIndex)",
                    initiallyRevealed: initiallyRevealedSpoilers,
                    loadEmoticon: loadEmoticon
                )
                .foregroundStyle(HaloBubbleSecondaryInk())
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        case .list(let items):
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                ForEach(Array(items.enumerated()), id: \.offset) { itemIndex, item in
                    HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.xs) {
                        Text(item.marker)
                            .font(HaloTypography.body)
                            .foregroundStyle(HaloBubbleSecondaryInk())
                            .fixedSize()
                        InlineSegmentsView(
                            segments: item.segments,
                            idPrefix: "l\(blockIndex)-\(itemIndex)",
                            initiallyRevealed: initiallyRevealedSpoilers,
                            loadEmoticon: loadEmoticon
                        )
                    }
                    .padding(.leading, CGFloat(min(item.depth, 5)) * 14)
                }
            }
        case .table(let table):
            SafeTableView(table: table)
        case .divider:
            Divider()
                .padding(.vertical, HaloSpacing.xxs)
        }
    }
}

private struct InlineSegmentsView: View {
    let segments: [RichTextDocument.InlineSegment]
    let idPrefix: String
    let initiallyRevealed: Set<String>
    let loadEmoticon: (@MainActor (String) async -> Data?)?
    @Environment(\.haloOnSolidBubble) private var onSolidBubble

    private var hasEmoticons: Bool {
        segments.contains { if case .emoticon = $0 { true } else { false } }
    }

    var body: some View {
        if segments.count == 1, case .styled(let attr) = segments[0] {
            Text(onSolidBubble ? attr.underliningLinks() : attr)
                .fixedSize(horizontal: false, vertical: true)
        } else if hasEmoticons {
            EmoticonFlowLayout(spacing: HaloSpacing.xxs, lineSpacing: HaloSpacing.xxs) {
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    switch segment {
                    case .styled(let attr):
                        let trimmed = Self.trimEdgeWhitespace(attr)
                        if !trimmed.characters.isEmpty {
                            Text(onSolidBubble ? trimmed.underliningLinks() : trimmed)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    case .emoticon(let shortcode, let mxcURL):
                        InlineEmoticonView(shortcode: shortcode, mxcURL: mxcURL, size: 24, load: loadEmoticon)
                    case .spoiler(let reason, let content):
                        let key = "\(idPrefix)-\(index)"
                        SpoilerPillView(
                            reason: reason,
                            content: content,
                            initiallyRevealed: initiallyRevealed.contains(key)
                        )
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    switch segment {
                    case .styled(let attr):
                        let trimmed = Self.trimEdgeWhitespace(attr)
                        if !trimmed.characters.isEmpty {
                            Text(onSolidBubble ? trimmed.underliningLinks() : trimmed)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    case .spoiler(let reason, let content):
                        let key = "\(idPrefix)-\(index)"
                        SpoilerPillView(
                            reason: reason,
                            content: content,
                            initiallyRevealed: initiallyRevealed.contains(key)
                        )
                    case .emoticon(let shortcode, let mxcURL):
                        InlineEmoticonView(shortcode: shortcode, mxcURL: mxcURL, size: 24, load: loadEmoticon)
                    }
                }
            }
        }
    }

    private static func trimEdgeWhitespace(_ attr: AttributedString) -> AttributedString {
        var result = attr
        while let first = result.characters.first, first.isWhitespace {
            result.removeSubrange(result.startIndex..<result.index(afterCharacter: result.startIndex))
        }
        while let last = result.characters.last, last.isWhitespace {
            result.removeSubrange(result.index(beforeCharacter: result.endIndex)..<result.endIndex)
        }
        return result
    }
}

/// Renders an authenticated `mxc://` MSC2545 custom inline emoticon, falling back to its `:shortcode:` text.
struct InlineEmoticonView: View {
    let shortcode: String
    let mxcURL: String
    var size: CGFloat = 24
    let load: (@MainActor (String) async -> Data?)?
    @State private var data: Data?

    var body: some View {
        Group {
            #if canImport(UIKit)
            if let data {
                AnimatedStickerView(data: data)
                    .frame(width: size, height: size)
                    .clipped()
            } else {
                Text(shortcode)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloBubbleSecondaryInk())
            }
            #else
            Text(shortcode)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloBubbleSecondaryInk())
            #endif
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shortcode)
        .accessibilityIdentifier("inline-emoticon")
        .task(id: mxcURL) {
            guard data == nil, let load else { return }
            data = await load(mxcURL)
        }
    }
}

/// Simple left-aligned horizontal wrapping layout for inline text + custom emoticons.
private struct EmoticonFlowLayout: Layout {
    let spacing: CGFloat
    let lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .greatestFiniteMagnitude
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxRowWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth.isFinite ? maxWidth : nil, height: nil))
            if x > 0 && x + spacing + size.width > maxWidth {
                maxRowWidth = max(maxRowWidth, x)
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            x += (x > 0 ? spacing : 0) + size.width
            rowHeight = max(rowHeight, size.height)
        }
        maxRowWidth = max(maxRowWidth, x)
        return CGSize(width: maxRowWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX && x + spacing + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            let originX = x > bounds.minX ? x + spacing : x
            subview.place(
                at: CGPoint(x: originX, y: y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            x = originX + size.width
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// Monospaced fenced code block with optional language label and one-tap Copy button.
struct CodeBlockView: View {
    let language: String?
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: HaloSpacing.s) {
                Text(language?.uppercased() ?? String(localized: "CODE", bundle: .module))
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(HaloColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: HaloSpacing.s)
                #if canImport(UIKit)
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                } label: {
                    HStack(spacing: HaloSpacing.xxs) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? String(localized: "Copied", bundle: .module) : String(localized: "Copy", bundle: .module))
                            .fixedSize()
                    }
                    .font(HaloTypography.captionEmphasis)
                    .foregroundStyle(copied ? HaloColor.success : HaloColor.accent)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copied ? String(localized: "Code copied", bundle: .module) : String(localized: "Copy code", bundle: .module))
                .accessibilityIdentifier("code-block-copy")
                #endif
            }
            .padding(.horizontal, HaloSpacing.s)
            .padding(.vertical, HaloSpacing.xs)
            .background(HaloColor.bgSecondary.opacity(0.6))

            Divider()

            let codeText = Text(code)
                .font(.footnote.monospaced())
                .foregroundStyle(HaloColor.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: true, vertical: true)
                .padding(HaloSpacing.s)

            ViewThatFits(in: .horizontal) {
                codeText
                ScrollView(.horizontal, showsIndicators: true) {
                    codeText
                }
            }
        }
        .background(HaloColor.bgPrimary.opacity(0.85))
        .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                .strokeBorder(HaloColor.textSecondary.opacity(0.25), lineWidth: 1)
        )
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
        .accessibilityIdentifier("code-block")
    }
}

/// Matrix `data-mx-spoiler` pill: hidden by default behind a reason label; tap toggles reveal/hide.
struct SpoilerPillView: View {
    let reason: String?
    let content: AttributedString
    @State private var isRevealed: Bool

    init(reason: String?, content: AttributedString, initiallyRevealed: Bool = false) {
        self.reason = reason
        self.content = content
        _isRevealed = State(initialValue: initiallyRevealed)
    }

    private var headerTitle: String {
        if let reason, !reason.isEmpty {
            return String(localized: "Spoiler: \(reason)", bundle: .module)
        }
        return String(localized: "Spoiler", bundle: .module)
    }

    var body: some View {
        Button {
            isRevealed.toggle()
        } label: {
            if isRevealed {
                VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                    HStack(spacing: HaloSpacing.xxs) {
                        Image(systemName: "eye")
                            .font(.caption2)
                        Text(headerTitle)
                            .font(HaloTypography.captionEmphasis)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(HaloColor.textSecondary)
                    Text(content)
                        .foregroundStyle(HaloColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, HaloSpacing.s)
                .padding(.vertical, HaloSpacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(HaloColor.bgPrimary.opacity(0.75), in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                        .strokeBorder(HaloColor.textSecondary.opacity(0.25), lineWidth: 1)
                )
            } else {
                HStack(spacing: HaloSpacing.xs) {
                    Image(systemName: "eye.slash.fill")
                        .font(.caption)
                    Text(headerTitle)
                        .font(HaloTypography.captionEmphasis)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(HaloColor.textPrimary)
                .padding(.horizontal, HaloSpacing.s)
                .padding(.vertical, HaloSpacing.xs)
                .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                        .strokeBorder(HaloColor.textSecondary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                )
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isRevealed ? String(localized: "\(headerTitle), revealed", bundle: .module) : String(localized: "\(headerTitle), hidden", bundle: .module))
        .accessibilityHint(isRevealed ? String(localized: "Double tap to hide", bundle: .module) : String(localized: "Double tap to reveal", bundle: .module))
        .accessibilityIdentifier("spoiler-toggle")
    }
}

/// Safe horizontally-scrollable grid for Matrix HTML tables, bounded by `RichTextParser` caps.
struct SafeTableView: View {
    let table: RichTextDocument.Table

    private var columnCount: Int {
        max(table.headers.count, table.rows.map(\.count).max() ?? 0)
    }

    var body: some View {
        let grid = Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            if !table.headers.isEmpty {
                GridRow {
                    ForEach(0..<columnCount, id: \.self) { col in
                        let cell = col < table.headers.count ? table.headers[col] : ""
                        Text(cell)
                            .font(HaloTypography.captionEmphasis)
                            .foregroundStyle(HaloColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minWidth: 64, maxWidth: 200, alignment: .leading)
                            .padding(.horizontal, HaloSpacing.s)
                            .padding(.vertical, HaloSpacing.xs)
                    }
                }
                .background(HaloColor.bgSecondary)
                Divider()
            }
            ForEach(Array(table.rows.enumerated()), id: \.offset) { rowIndex, row in
                if rowIndex > 0 { Divider() }
                GridRow {
                    ForEach(0..<columnCount, id: \.self) { col in
                        let cell = col < row.count ? row[col] : ""
                        Text(cell)
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minWidth: 64, maxWidth: 200, alignment: .leading)
                            .padding(.horizontal, HaloSpacing.s)
                            .padding(.vertical, HaloSpacing.xs)
                    }
                }
                .background(rowIndex.isMultiple(of: 2) ? HaloColor.bgPrimary.opacity(0.6) : HaloColor.bgSecondary.opacity(0.35))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                .strokeBorder(HaloColor.textSecondary.opacity(0.25), lineWidth: 1)
        )

        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
            ViewThatFits(in: .horizontal) {
                grid
                ScrollView(.horizontal, showsIndicators: true) {
                    grid
                }
            }
            if table.truncated {
                Text("Table truncated", bundle: .module)
                    .font(HaloTypography.caption)
                    .foregroundStyle(HaloBubbleSecondaryInk())
            }
        }
        .accessibilityIdentifier("rich-text-table")
    }
}
#endif
