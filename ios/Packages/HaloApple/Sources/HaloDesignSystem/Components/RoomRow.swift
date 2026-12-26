import SwiftUI

public struct RoomRow<AvatarContent: View>: View {
    private let name: String
    private let preview: String?
    private let timestamp: String?
    private let hasUnread: Bool
    private let isMuted: Bool
    private let isFavourite: Bool
    private let indicator: UnreadIndicator.Style
    private let previewIdentifier: String?
    private let avatar: AvatarContent

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        name: String,
        preview: String? = nil,
        timestamp: String? = nil,
        hasUnread: Bool = false,
        isMuted: Bool = false,
        isFavourite: Bool = false,
        indicator: UnreadIndicator.Style = .none,
        previewIdentifier: String? = nil,
        @ViewBuilder avatar: () -> AvatarContent
    ) {
        self.name = name
        self.preview = preview
        self.timestamp = timestamp
        self.hasUnread = hasUnread
        self.isMuted = isMuted
        self.isFavourite = isFavourite
        self.indicator = indicator
        self.previewIdentifier = previewIdentifier
        self.avatar = avatar()
    }

    /// Combined VoiceOver label for a room row.
    public nonisolated static func accessibilitySummary(
        name: String,
        preview: String?,
        timestamp: String?,
        isMuted: Bool,
        isFavourite: Bool,
        indicator: UnreadIndicator.Style,
        hasUnread: Bool = false
    ) -> String {
        var parts: [String] = [name]
        if isFavourite { parts.append(String(localized: "Favourite", bundle: .module)) }
        if isMuted { parts.append(String(localized: "Muted", bundle: .module)) }
        switch indicator {
        case .none:
            if hasUnread {
                parts.append(String(localized: "unread messages", bundle: .module))
            }
        case .dot, .approximate:
            parts.append(String(localized: "unread messages", bundle: .module))
        case .count(let n):
            parts.append(String(localized: "\(n) unread messages", bundle: .module))
        case .mentions(let n):
            parts.append(String(localized: "\(n) mentions", bundle: .module))
        }
        if let preview, !preview.isEmpty {
            parts.append(String(localized: "last message \(preview)", bundle: .module))
        }
        if let timestamp, !timestamp.isEmpty {
            parts.append(timestamp)
        }
        return parts.joined(separator: ", ")
    }

    /// Splits a leading sender prefix such as `"You:"` or `"shirdn:"` from the preview body so it can be emphasized.
    public nonisolated static func splitPreviewPrefix(_ text: String) -> (prefix: String, body: String)? {
        guard let range = text.range(of: ": ") else { return nil }
        let prefixWithoutColon = text[..<range.lowerBound]
        guard !prefixWithoutColon.isEmpty,
              prefixWithoutColon.count <= 40,
              !prefixWithoutColon.contains("\n"),
              !prefixWithoutColon.contains("://")
        else { return nil }
        let colonEnd = text.index(after: range.lowerBound)
        return (String(text[..<colonEnd]), String(text[colonEnd...]))
    }

    /// Collapses line breaks so multi-line messages fill the single preview line instead of truncating at the first newline.
    public nonisolated static func singleLinePreview(_ text: String) -> String {
        text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Formats the preview with a softened sender prefix, flattening line breaks only after prefix detection so a colon on a later line cannot look like a sender.
    public nonisolated static func previewAttributedString(_ text: String, singleLine: Bool = true) -> AttributedString {
        guard let (prefix, rest) = splitPreviewPrefix(text) else {
            return AttributedString(singleLine ? singleLinePreview(text) : text)
        }
        var attributed = AttributedString(prefix)
        attributed.font = HaloTypography.subheadline.weight(.medium)
        if singleLine {
            let flattened = singleLinePreview(rest)
            if !flattened.isEmpty {
                attributed.append(AttributedString(" \(flattened)"))
            }
        } else {
            attributed.append(AttributedString(rest))
        }
        return attributed
    }

    public var body: some View {
        let isAccessibility = dynamicTypeSize.isAccessibilitySize
        HStack(alignment: isAccessibility ? .top : .center, spacing: 14) {
            avatar
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                if isAccessibility {
                    titleRow
                    HStack(spacing: HaloSpacing.xs) {
                        timestampText
                        UnreadIndicator(indicator)
                    }
                    if let preview {
                        previewText(preview)
                    }
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.xs) {
                        titleRow
                        Spacer(minLength: HaloSpacing.xs)
                        timestampText
                    }
                    if preview != nil || indicator != .none {
                        HStack(alignment: .center, spacing: HaloSpacing.xs) {
                            if let preview {
                                previewText(preview)
                            }
                            if indicator != .none {
                                Spacer(minLength: HaloSpacing.xs)
                                UnreadIndicator(indicator)
                            }
                        }
                    }
                }
            }
            .alignmentGuide(.listRowSeparatorLeading) { dimensions in
                dimensions[.leading]
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 68, alignment: isAccessibility ? .top : .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Self.accessibilitySummary(
                name: name,
                preview: preview,
                timestamp: timestamp,
                isMuted: isMuted,
                isFavourite: isFavourite,
                indicator: indicator,
                hasUnread: hasUnread
            )
        )
    }

    private var titleRow: some View {
        HStack(spacing: HaloSpacing.xs) {
            Text(name)
                .font(hasUnread ? HaloTypography.body.weight(.bold) : HaloTypography.bodyEmphasis)
                .foregroundStyle(HaloColor.textPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            if isFavourite {
                Image(systemName: "star.fill")
                    .foregroundStyle(HaloColor.warning)
                    .imageScale(.small)
                    .accessibilityLabel(String(localized: "Favourite", bundle: .module))
            }
            if isMuted {
                Image(systemName: "bell.slash")
                    .foregroundStyle(HaloColor.textSecondary)
                    .imageScale(.small)
                    .accessibilityLabel(String(localized: "Muted", bundle: .module))
            }
        }
    }

    @ViewBuilder
    private var timestampText: some View {
        if let timestamp {
            Text(timestamp)
                .font(HaloTypography.caption)
                .monospacedDigit()
                .foregroundStyle(HaloColor.textSecondary)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private func previewText(_ text: String) -> some View {
        let isAccessibility = dynamicTypeSize.isAccessibilitySize
        let base = Text(Self.previewAttributedString(text, singleLine: !isAccessibility))
            .font(HaloTypography.subheadline)
            .foregroundStyle(HaloColor.textSecondary)
            .lineLimit(isAccessibility ? 3 : 1)
        if let previewIdentifier {
            base.accessibilityIdentifier(previewIdentifier)
        } else {
            base
        }
    }
}

#Preview("RoomRow — Light") {
    List {
        RoomRow(
            name: "shirdn",
            preview: "shirdn: port: 7890\nsocks-port: 7891...",
            timestamp: "Jun 26",
            hasUnread: true,
            indicator: .count(3)
        ) {
            AvatarCircle(name: "shirdn", imageData: nil, size: 48)
        }
        RoomRow(
            name: "Moments",
            preview: "You: Image",
            timestamp: "Apr 10",
            hasUnread: false,
            isFavourite: true,
            indicator: .none
        ) {
            AvatarCircle(name: "Moments", imageData: nil, size: 48)
        }
        RoomRow(
            name: "Design Ops",
            preview: "Bob mentioned you: check the tokens",
            timestamp: "Nov 4, 2025",
            hasUnread: true,
            isMuted: true,
            indicator: .mentions(1)
        ) {
            AvatarCircle(name: "Design Ops", imageData: nil, size: 48)
        }
    }
    .listStyle(.plain)
}

#Preview("RoomRow — Dark") {
    List {
        RoomRow(
            name: "Alice",
            preview: "See you at 10:30!",
            timestamp: "10:42",
            hasUnread: true,
            indicator: .approximate
        ) {
            AvatarCircle(name: "Alice", imageData: nil, size: 48)
        }
    }
    .listStyle(.plain)
    .preferredColorScheme(.dark)
}

#Preview("RoomRow — AX5") {
    List {
        RoomRow(
            name: "Alice",
            preview: "See you at 10:30!",
            timestamp: "10:42",
            hasUnread: true,
            isFavourite: true,
            indicator: .count(3)
        ) {
            AvatarCircle(name: "Alice", imageData: nil, size: 48)
        }
    }
    .listStyle(.plain)
    .environment(\.dynamicTypeSize, .accessibility5)
}
