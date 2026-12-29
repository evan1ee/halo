import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// Room info → Message colors: this chat's own sent and received pair, or whatever Settings says. A tap applies at once.
struct RoomMessageColorsPicker: View {
    let store: RoomBackgroundStore
    let room: RoomID
    @State private var error: String?
    @Environment(\.haloBubbleTheme) private var globalTheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 140 : 96), spacing: HaloSpacing.m)]
    }

    static func name(of theme: HaloBubbleTheme?) -> String {
        theme?.title ?? String(localized: "Default", bundle: .module)
    }

    var body: some View {
        let own = store.bubbleTheme(for: room)
        ScrollView {
            VStack(alignment: .leading, spacing: HaloSpacing.l) {
                ChatLookPreview(backdrop: store.backdrop(for: room))
                    .environment(\.haloBubbleTheme, own ?? globalTheme)
                if let error {
                    Text(error).font(HaloTypography.meta).foregroundStyle(HaloColor.danger)
                }
                LazyVGrid(columns: columns, spacing: HaloSpacing.m) {
                    tile(nil, title: String(localized: "Use default", bundle: .module), isSelected: own == nil)
                    ForEach(HaloBubbleTheme.allCases) { theme in
                        tile(theme, title: theme.title, isSelected: theme == own)
                    }
                }
                Text("Colors for the messages you receive and send, in this chat. Only you see them.", bundle: .module)
                    .font(HaloTypography.meta).foregroundStyle(HaloColor.textSecondary)
            }
            .padding(HaloSpacing.l)
        }
        .background(HaloColor.bgSecondary)
        .navigationTitle(String(localized: "Message colors", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .haloFeedback(.reaction, trigger: own)
    }

    private func tile(_ theme: HaloBubbleTheme?, title: String, isSelected: Bool) -> some View {
        Button { select(theme) } label: {
            LookTile(title: title, isSelected: isSelected, height: 96) {
                BubblePairPicture().environment(\.haloBubbleTheme, theme ?? globalTheme)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("room-message-colors-\(theme?.rawValue ?? "default")")
    }

    private func select(_ theme: HaloBubbleTheme?) {
        do throws(HaloError) {
            try store.setMessageColors(theme?.rawValue, for: room)
            error = nil
        } catch {
            self.error = HaloErrorCopy.message(for: error)
        }
    }
}
