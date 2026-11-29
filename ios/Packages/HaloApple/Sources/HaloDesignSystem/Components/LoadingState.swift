import SwiftUI

/// Skeleton loading placeholders using `.redacted(reason: .placeholder)` (`docs/design/DESIGN_SYSTEM.md` §7–8).
///
/// Used instead of a centred spinner when a list, grid, detail page, or timeline has no cached content yet.
public struct LoadingState: View {
    public enum Style: Sendable, Equatable {
        case roomList(count: Int = 8)
        case timeline(count: Int = 6)
        case rows(count: Int = 5)
        case grid(columns: Int = 3, count: Int = 9)
        case detail(rows: Int = 4)
    }

    /// How long a chat list may load before its placeholder appears. Cached chats usually arrive within this, and a
    /// placeholder shown for a fifth of a second reads as a flash (founder report on iPhone).
    public static let roomListDelay: Duration = .milliseconds(500)

    private let style: Style
    @State private var roomListIsDue = false

    public init(_ style: Style = .roomList()) {
        self.style = style
    }

    public var body: some View {
        switch style {
        case .roomList(let count):
            // The chat list's own style, margins and row measures: anything else reads as a flash when the rooms arrive.
            List {
                ForEach(0..<max(1, count), id: \.self) { index in
                    placeholderRow(index: index, avatarSize: 52)
                        .frame(minHeight: 56, alignment: .top)
                        .alignmentGuide(.listRowSeparatorLeading) { _ in 52 + HaloSpacing.m }
                }
                .listSectionSeparator(.hidden, edges: .top)
            }
            .listStyle(.plain)
            .contentMargins(.top, 8, for: .scrollContent)
            .redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityLabel(String(localized: "Loading conversations", bundle: .module))
            .opacity(roomListIsDue ? 1 : 0)
            .task {
                do { try await Task.sleep(for: Self.roomListDelay) } catch { return }
                roomListIsDue = true
            }
        case .timeline(let count):
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                ForEach(0..<max(1, count), id: \.self) { index in
                    let isOwn = index.isMultiple(of: 2)
                    HStack {
                        if isOwn { Spacer(minLength: 60) }
                        Text(isOwn ? String(localized: "Placeholder sent message", bundle: .module) : String(localized: "Placeholder received message text here", bundle: .module))
                            .font(HaloTypography.body)
                            .padding(.horizontal, HaloSpacing.m)
                            .padding(.vertical, HaloSpacing.s)
                            .background(
                                isOwn ? HaloColor.bubbleOwn : HaloColor.bubbleOther,
                                in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous)
                            )
                        if !isOwn { Spacer(minLength: 60) }
                    }
                }
                Spacer()
            }
            .padding(HaloSpacing.l)
            .redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityLabel(String(localized: "Loading messages", bundle: .module))
        case .rows(let count):
            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                ForEach(0..<max(1, count), id: \.self) { index in
                    placeholderRow(index: index)
                }
            }
            .padding(.vertical, HaloSpacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityLabel(String(localized: "Loading", bundle: .module))
        case .grid(let columns, let count):
            let columnCount = max(1, columns)
            let gridItems = Array(repeating: GridItem(.flexible(), spacing: HaloSpacing.xs), count: columnCount)
            LazyVGrid(columns: gridItems, spacing: HaloSpacing.xs) {
                ForEach(0..<max(1, count), id: \.self) { _ in
                    RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                        .fill(HaloColor.bgSecondary)
                        .aspectRatio(1, contentMode: .fit)
                }
            }
            .padding(HaloSpacing.m)
            .frame(maxWidth: .infinity, alignment: .top)
            .redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityLabel(String(localized: "Loading media", bundle: .module))
        case .detail(let rows):
            VStack(spacing: HaloSpacing.l) {
                VStack(spacing: HaloSpacing.s) {
                    Circle()
                        .fill(HaloColor.bgSecondary)
                        .frame(width: 80, height: 80)
                    Text("Display name placeholder", bundle: .module)
                        .font(HaloTypography.title)
                    Text("Secondary detail placeholder", bundle: .module)
                        .font(HaloTypography.meta)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, HaloSpacing.l)

                VStack(alignment: .leading, spacing: HaloSpacing.m) {
                    ForEach(0..<max(1, rows), id: \.self) { index in
                        VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                            Text(index.isMultiple(of: 2) ? String(localized: "Detail row title", bundle: .module) : String(localized: "Additional setting", bundle: .module))
                                .font(HaloTypography.bodyEmphasis)
                            Text("Placeholder description value", bundle: .module)
                                .font(HaloTypography.meta)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(HaloSpacing.m)
                        .background(
                            HaloColor.bgSecondary,
                            in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous)
                        )
                    }
                }
                Spacer()
            }
            .padding(.horizontal, HaloSpacing.l)
            .redacted(reason: .placeholder)
            .allowsHitTesting(false)
            .accessibilityLabel(String(localized: "Loading details", bundle: .module))
        }
    }

    private func placeholderRow(index: Int, avatarSize: CGFloat = 40) -> some View {
        HStack(alignment: avatarSize > 40 ? .top : .center, spacing: HaloSpacing.m) {
            Circle()
                .fill(HaloColor.bgSecondary)
                .frame(width: avatarSize, height: avatarSize)
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                HStack {
                    Text(index.isMultiple(of: 2) ? String(localized: "Conversation name", bundle: .module) : String(localized: "Project channel", bundle: .module))
                        .font(HaloTypography.bodyEmphasis)
                    Spacer()
                    Text("10:42")
                        .font(HaloTypography.caption)
                }
                Text("Latest message preview placeholder text", bundle: .module)
                    .font(HaloTypography.meta)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, avatarSize > 40 ? HaloSpacing.xs : HaloSpacing.xxs)
    }
}

#Preview("LoadingState — Room List Light") {
    LoadingState(.roomList(count: 6))
}

#Preview("LoadingState — Timeline Dark") {
    LoadingState(.timeline(count: 5))
        .preferredColorScheme(.dark)
}

#Preview("LoadingState — Grid") {
    LoadingState(.grid(columns: 3, count: 9))
}

#Preview("LoadingState — Detail") {
    LoadingState(.detail(rows: 4))
}

#Preview("LoadingState — AX5") {
    LoadingState(.rows(count: 4))
        .padding(.horizontal)
        .environment(\.dynamicTypeSize, .accessibility5)
}
