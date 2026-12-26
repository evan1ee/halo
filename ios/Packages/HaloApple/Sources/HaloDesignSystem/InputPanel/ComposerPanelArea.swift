#if canImport(SwiftUI)
import SwiftUI

/// The space under the composer where Halo's panels take the keyboard's place.
///
/// Its height follows `ComposerInputController.areaHeight` (the keyboard's height while the keyboard is up, the panel's
/// while a panel is shown), animated with the keyboard's measured curve. The panel itself is laid
/// out at its full height and pinned to the top, so as the area grows or shrinks the panel slides in from below like the
/// keyboard does instead of squashing. The background reaches under the home indicator.
public struct ComposerPanelArea<Content: View>: View {
    private let controller: ComposerInputController
    private let content: (ComposerPanel) -> Content

    public init(controller: ComposerInputController, @ViewBuilder content: @escaping (ComposerPanel) -> Content) {
        self.controller = controller
        self.content = content
    }

    public var body: some View {
        let area = controller.areaHeight
        let state = controller.state
        let full = state.panelSearching ? ComposerPanelMetrics.searchHeight
            : state.panelExpanded ? controller.expandedHeight : controller.panelHeight
        ZStack(alignment: .top) {
            if let panel = controller.state.displayedPanel {
                content(panel)
                    .frame(height: max(full, area), alignment: .top)
                    .transition(.opacity)
                    .id(panel)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: area, alignment: .top)
        // Clips like the keyboard (rounded top), but reaches under the home indicator so a panel's grid shows there.
        .mask(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: HaloRadius.sheet, topTrailingRadius: HaloRadius.sheet, style: .continuous)
                .ignoresSafeArea(.container, edges: .bottom)
        }
        .background(alignment: .top) {
            // Only under a panel: with the keyboard alone the area sits behind the (translucent) keyboard and stays clear.
            if area > 0, state.displayedPanel != nil {
                // Rounded top corners like the system keyboard's, so swapping the two keeps the same silhouette.
                UnevenRoundedRectangle(topLeadingRadius: HaloRadius.sheet, topTrailingRadius: HaloRadius.sheet, style: .continuous)
                    .fill(HaloColor.bgSecondary)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("composer-panel-area")
    }
}

/// A panel's own "add" key, drawn by whoever draws the panel's tab pill so it sits level with it. The panel names it
/// through `PanelCreateActionKey` (the value is its accessibility label; `nil` for no key) and is told of a tap through
/// `panelCreateRequested`, which it sets back to false once handled.
public struct PanelCreateActionKey: PreferenceKey {
    public static let defaultValue: String? = nil
    public static func reduce(value: inout String?, nextValue: () -> String?) { value = value ?? nextValue() }
}

public extension EnvironmentValues {
    @Entry var panelCreateRequested: Binding<Bool> = .constant(false)
}

/// A floating capsule that switches a panel's tabs ("GIFs · Stickers · Emoji", "Gallery · File"), drawn as Liquid Glass.
public struct PanelTabPill<Tab: Hashable & Identifiable>: View {
    public struct Item: Identifiable {
        public let tab: Tab
        public let title: String
        public let systemImage: String?
        /// A Halo-drawn icon where SF Symbols has none (the sticker); used instead of `systemImage`.
        public let glyph: PanelGlyph?
        public let identifier: String
        public var id: Tab.ID { tab.id }

        public init(tab: Tab, title: String, systemImage: String? = nil, glyph: PanelGlyph? = nil, identifier: String) {
            self.tab = tab
            self.title = title
            self.systemImage = systemImage
            self.glyph = glyph
            self.identifier = identifier
        }
    }

    private let items: [Item]
    private let stacked: Bool
    private let showsTitles: Bool
    @Binding private var selection: Tab
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - stacked: icon above a small title (the attachment panel), instead of a one-line title.
    ///   - showsTitles: false for icons alone (the expression panel); VoiceOver and the large content viewer keep them.
    public init(items: [Item], selection: Binding<Tab>, stacked: Bool = false, showsTitles: Bool = true) {
        self.items = items
        self.stacked = stacked
        self.showsTitles = showsTitles
        _selection = selection
    }

    public var body: some View {
        HStack(spacing: HaloSpacing.xxs) {
            ForEach(items) { item in
                Button {
                    HaloMotion.animate(HaloMotion.stickerPanel(reduceMotion: reduceMotion)) { selection = item.tab }
                } label: {
                    Group {
                        if stacked, item.systemImage != nil || item.glyph != nil {
                            // The tabs share the pill's width and the titles shrink to fit, so five tabs fit a narrow
                            // iPhone (17e) at large text sizes too (founder: "the tab's length is long").
                            VStack(spacing: HaloSpacing.xxs) {
                                Group {
                                    if let symbol = item.systemImage {
                                        Image(systemName: symbol).font(HaloTypography.title)
                                    } else if item.glyph == .sticker {
                                        StickerGlyph().frame(width: 26, height: 26)
                                    }
                                }
                                .frame(height: 26)
                                if showsTitles {
                                    // The accent on the selected tab's grey capsule fails the contrast check for text this small: the icon alone carries it.
                                    Text(item.title).font(HaloTypography.captionEmphasis).minimumScaleFactor(0.6)
                                        .foregroundStyle(selection == item.tab ? HaloColor.textPrimary : HaloColor.textSecondary)
                                }
                            }
                            // Titled tabs share the pill's width; icons alone sit close together in a compact pill.
                            .frame(maxWidth: showsTitles ? .infinity : nil)
                            .frame(width: showsTitles ? nil : 52)
                        } else if let symbol = item.systemImage {
                            Label(item.title, systemImage: symbol).font(HaloTypography.bodyEmphasis)
                        } else {
                            Text(item.title).font(HaloTypography.bodyEmphasis)
                        }
                    }
                    .lineLimit(1)
                    .foregroundStyle(selection == item.tab ? (stacked ? HaloColor.accent : HaloColor.textPrimary) : HaloColor.textSecondary)
                    .padding(.horizontal, stacked ? HaloSpacing.xxs : HaloSpacing.l)
                    .padding(.vertical, stacked ? HaloSpacing.xs : 0)
                    .frame(minHeight: 44)
                    .background {
                        if selection == item.tab {
                            if reduceMotion {
                                Capsule().fill(HaloColor.textPrimary.opacity(0.1))
                            } else {
                                Capsule().fill(HaloColor.textPrimary.opacity(0.1)).matchedGeometryEffect(id: "tab", in: highlight)
                            }
                        }
                    }
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selection == item.tab ? [.isSelected] : [])
                .accessibilityIdentifier(item.identifier)
                .accessibilityShowsLargeContentViewer {
                    if let symbol = item.systemImage { Label(item.title, systemImage: symbol) } else { Text(item.title) }
                }
            }
        }
        .padding(HaloSpacing.xs)
        .haloGlass(.regular, in: .capsule)
        .padding(.horizontal, stacked && showsTitles ? HaloSpacing.m : 0)
        // The pill floats at a fixed height: past these sizes its titles would truncate (the large content viewer shows them).
        .dynamicTypeSize(stacked ? ...DynamicTypeSize.xxLarge : ...DynamicTypeSize.xxxLarge)
    }
}

/// Icons Halo draws itself where SF Symbols has none.
public enum PanelGlyph: Sendable {
    /// A sticker: a page with its top-right corner folded and a smiling face.
    case sticker
}

/// The sticker icon, drawn as a line icon to sit with SF Symbols in the tab pill; takes the foreground style.
struct StickerGlyph: View {
    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            StickerShape().stroke(style: StrokeStyle(lineWidth: side * 0.09, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

private struct StickerShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + (x - 0.5) * side, y: rect.midY + (y - 0.5) * side)
        }
        let radius = side * 0.16
        var path = Path()
        // The page: rounded corners, the top-right one folded down.
        path.move(to: point(0.12 + 0.16, 0.1))
        path.addLine(to: point(0.62, 0.1))
        path.addLine(to: point(0.88, 0.36))
        path.addLine(to: point(0.88, 0.9 - 0.16))
        path.addArc(tangent1End: point(0.88, 0.9), tangent2End: point(0.7, 0.9), radius: radius)
        path.addLine(to: point(0.12 + 0.16, 0.9))
        path.addArc(tangent1End: point(0.12, 0.9), tangent2End: point(0.12, 0.7), radius: radius)
        path.addLine(to: point(0.12, 0.26))
        path.addArc(tangent1End: point(0.12, 0.1), tangent2End: point(0.3, 0.1), radius: radius)
        path.closeSubpath()
        // The fold.
        path.move(to: point(0.62, 0.1))
        path.addLine(to: point(0.62, 0.28))
        path.addQuadCurve(to: point(0.7, 0.36), control: point(0.62, 0.36))
        path.addLine(to: point(0.88, 0.36))
        // The face.
        let eye = side * 0.025
        for x in [0.38, 0.6] {
            path.addEllipse(in: CGRect(origin: point(x, 0.52), size: .zero).insetBy(dx: -eye * 0.6, dy: -eye))
        }
        path.move(to: point(0.38, 0.66))
        path.addQuadCurve(to: point(0.6, 0.66), control: point(0.49, 0.78))
        return path
    }
}

/// The symbol of a composer control in its fixed 44 pt place. Like the system's bars it stops growing before it outgrows
/// that place; the button around it offers the large content viewer instead.
public struct ComposerGlyph: View {
    private let systemImage: String
    private let font: Font

    public init(_ systemImage: String, font: Font = HaloTypography.headline) {
        self.systemImage = systemImage
        self.font = font
    }

    public var body: some View {
        Image(systemName: systemImage)
            .font(font)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(width: 44, height: 44)
    }
}

/// A round Liquid Glass button for the composer row (attach, send) and panel corners.
public struct ComposerCircleButton: View {
    private let systemImage: String
    private let label: String
    private let prominent: Bool
    private let action: () -> Void

    public init(systemImage: String, label: String, prominent: Bool = false, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.label = label
        self.prominent = prominent
        self.action = action
    }

    public var body: some View {
        Button(action: action) { ComposerCircleGlyph(systemImage: systemImage, prominent: prominent) }
            .buttonStyle(.plain)
            .modifier(ComposerCircleStyle(systemImage: systemImage, label: label, prominent: prominent))
    }
}

/// `ComposerCircleButton` with a menu on long press.
public struct ComposerCircleMenu<Items: View>: View {
    private let systemImage: String
    private let label: String
    private let prominent: Bool
    private let action: () -> Void
    private let items: Items

    public init(systemImage: String, label: String, prominent: Bool = false, action: @escaping () -> Void, @ViewBuilder items: () -> Items) {
        self.systemImage = systemImage
        self.label = label
        self.prominent = prominent
        self.action = action
        self.items = items()
    }

    public var body: some View {
        Menu { items } label: { ComposerCircleGlyph(systemImage: systemImage, prominent: prominent) } primaryAction: { action() }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .modifier(ComposerCircleStyle(systemImage: systemImage, label: label, prominent: prominent))
    }
}

private struct ComposerCircleGlyph: View {
    let systemImage: String
    let prominent: Bool

    var body: some View {
        ComposerGlyph(systemImage)
            .foregroundStyle(prominent ? HaloColor.onAccent : HaloColor.textPrimary)
            .contentShape(.circle)
    }
}

private struct ComposerCircleStyle: ViewModifier {
    let systemImage: String
    let label: String
    let prominent: Bool
    @Environment(\.hasRoomBackdrop) private var hasBackdrop
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let opaque = reduceTransparency || contrast == .increased
        let glass: Glass = {
            if prominent {
                return .regular.tint(HaloColor.accent).interactive()
            }
            if hasBackdrop {
                let tintOpacity = opaque ? 0.86 : (colorScheme == .dark ? 0.42 : 0.34)
                return .regular.tint(HaloColor.bgPrimary.opacity(tintOpacity)).interactive()
            }
            return .regular.interactive()
        }()
        content
            .haloGlass(glass, in: .circle)
            #if os(iOS)
            .hoverEffect(.highlight)
            #endif
            .accessibilityLabel(label)
            .accessibilityShowsLargeContentViewer { Label(label, systemImage: systemImage) }
    }
}
#endif
