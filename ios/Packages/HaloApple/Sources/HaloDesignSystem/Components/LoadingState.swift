import SwiftUI

/// Skeleton loading placeholders using `.redacted(reason: .placeholder)`.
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

    public init(_ style: Style = .roomList()) {
        self.style = style
    }

    public var body: some View {
        switch style {
        case .roomList(let count):
            // The chat list's own style and margins; the rows are the ones the chat list shows in its own `List` while loading.
            List { RoomListPlaceholderRows(count: count) }
                .listStyle(.plain)
                .contentMargins(.top, 8, for: .scrollContent)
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
                                HaloBubbleFill(isOwn: isOwn),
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
                    Self.placeholderRow(index: index)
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

    fileprivate static func placeholderRow(index: Int, avatarSize: CGFloat = 40) -> some View {
        HStack(alignment: .center, spacing: HaloSpacing.m) {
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
                    .font(avatarSize > 40 ? HaloTypography.subheadline : HaloTypography.meta)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, avatarSize > 40 ? HaloSpacing.xs : HaloSpacing.xxs)
    }
}

public extension View {
    /// Fades from a loading placeholder to what was loaded, instead of swapping them in one frame. Apply it to the view
    /// that chooses between the two.
    func haloLoadingFade(_ isLoading: Bool) -> some View {
        modifier(LoadingFade(isLoading: isLoading))
    }
}

private struct LoadingFade: ViewModifier {
    let isLoading: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // The ZStack stays while `content` switches branches: an animation on a `Group` is copied to each branch, so a
        // new branch would start with nothing to animate from.
        ZStack { content }
            .animation(HaloMotion.gentle(reduceMotion: reduceMotion), value: isLoading)
    }
}

/// The chat list's loading rows, for use inside a `List`: the same measures as the real rows, redacted, and invisible for
/// `LoadingState.roomListDelay` so chats that arrive quickly never flash a placeholder. The chat list keeps one `List` for
/// loading and loaded, so the rows are replaced in place instead of the whole list being swapped.
public struct RoomListPlaceholderRows: View {
    private let count: Int
    @State private var isDue = false

    public init(count: Int = 8) { self.count = count }

    public var body: some View {
        ForEach(0..<max(1, count), id: \.self) { index in
            // One element for VoiceOver, one timer and one trace for the whole block: the first row speaks for it.
            LoadingState.placeholderRow(index: index, avatarSize: 48)
                .frame(minHeight: 56, alignment: .center)
                .alignmentGuide(.listRowSeparatorLeading) { _ in 48 + HaloSpacing.m }
                .listRowInsets(EdgeInsets(top: 4, leading: HaloSpacing.l, bottom: 4, trailing: HaloSpacing.l))  // as the rows that replace it
                .opacity(isDue ? 1 : 0)
                .listRowSeparator(isDue ? .automatic : .hidden)
                .redacted(reason: .placeholder)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "Loading conversations", bundle: .module))
                .accessibilityHidden(index != 0)
                .onAppear { if index == 0 { LaunchTrace.note("skeleton:appear") } }
                .onDisappear { if index == 0 { LaunchTrace.note("skeleton:disappear") } }
                .task(id: index) {
                    guard index == 0 else { return }
                    do { try await Task.sleep(for: LoadingState.roomListDelay) } catch { return }
                    // The sleep can end just before the rows replace the placeholder; a busy main actor then resumes this
                    // after the placeholder has gone (cancelled), and it must not count as shown.
                    guard !Task.isCancelled else { return }
                    isDue = true
                    LaunchTrace.note("skeleton:visible")
                }
        }
        .listSectionSeparator(.hidden, edges: .top)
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
