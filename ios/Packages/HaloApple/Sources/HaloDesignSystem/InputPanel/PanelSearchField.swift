#if canImport(SwiftUI)
import SwiftUI

/// The search field at the top of a panel: a rounded field with a magnifier and a clear button. Panels with filters pass them
/// as `filters`: while the field is idle they sit inside the bar after a short "Search", scrolling sideways, as in the
/// system emoji keyboard; once the person types (or focuses the field) the field takes the whole bar and the filters step aside.
public struct PanelSearchField<Filters: View>: View {
    @Binding var text: String
    let placeholder: String
    let identifier: String
    let filters: Filters
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(text: Binding<String>, placeholder: String, identifier: String, @ViewBuilder filters: () -> Filters) {
        _text = text
        self.placeholder = placeholder
        self.identifier = identifier
        self.filters = filters()
    }

    private var hasFilters: Bool { Filters.self != EmptyView.self }
    private var idle: Bool { hasFilters && text.isEmpty && !focused }

    public var body: some View {
        HStack(spacing: HaloSpacing.s) {
            Image(systemName: "magnifyingglass").foregroundStyle(HaloColor.textSecondary).accessibilityHidden(true)
            TextField(idle ? String(localized: "Search", bundle: .module) : placeholder, text: $text)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                .accessibilityLabel(placeholder)
                .accessibilityIdentifier(identifier)
                .frame(minWidth: idle ? 56 : nil, maxWidth: idle ? 110 : nil)
                .fixedSize(horizontal: idle, vertical: false)
            if idle {
                ScrollView(.horizontal) {
                    HStack(spacing: HaloSpacing.xxs) { filters }
                        .padding(.trailing, HaloSpacing.s)
                }
                .scrollIndicators(.hidden)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                .transition(.opacity)
            } else if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(HaloColor.textSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .padding(.trailing, -HaloSpacing.m)
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Clear search", bundle: .module))
            }
        }
        .padding(.leading, HaloSpacing.m)
        .padding(.trailing, idle ? 0 : HaloSpacing.m)
        .frame(minHeight: 44)
        .background(HaloColor.textSecondary.opacity(0.12), in: .capsule)
        .clipShape(.capsule)
        .animation(HaloMotion.snappy(reduceMotion: reduceMotion), value: idle)
    }
}

public extension PanelSearchField where Filters == EmptyView {
    init(text: Binding<String>, placeholder: String, identifier: String) {
        self.init(text: text, placeholder: placeholder, identifier: identifier) { EmptyView() }
    }
}

/// One filter inside a `PanelSearchField`: an icon (or a short word), tinted and backed when selected.
public struct PanelSearchFilter<Content: View>: View {
    let title: String
    let selected: Bool
    let identifier: String
    let action: () -> Void
    let content: Content

    public init(_ title: String, selected: Bool = false, identifier: String, action: @escaping () -> Void,
                @ViewBuilder label: () -> Content) {
        self.title = title
        self.selected = selected
        self.identifier = identifier
        self.action = action
        self.content = label()
    }

    public var body: some View {
        Button(action: action) {
            content
                .font(HaloTypography.body)
                .foregroundStyle(selected ? HaloColor.accent : HaloColor.textSecondary)
                .padding(.horizontal, HaloSpacing.xs)
                .frame(minWidth: 44, minHeight: 44)
                .background(selected ? HaloColor.accent.opacity(0.15) : .clear, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(identifier)
    }
}

public extension PanelSearchFilter where Content == Image {
    init(_ title: String, systemImage: String, selected: Bool = false, identifier: String, action: @escaping () -> Void) {
        self.init(title, selected: selected, identifier: identifier, action: action) { Image(systemName: systemImage) }
    }
}
#endif
