#if canImport(SwiftUI)
import HaloDesignSystem
import SwiftUI

/// Notifications priming screen.
///
/// Explains why Halo needs notifications before triggering the one-time iOS system permission prompt.
public struct NotificationPrimingView: View {
    private let onTurnOn: () async -> Void
    private let onNotNow: () -> Void
    @State private var contentHeight: CGFloat?

    public init(onTurnOn: @escaping () async -> Void, onNotNow: @escaping () -> Void) {
        self.onTurnOn = onTurnOn
        self.onNotNow = onNotNow
    }

    public var body: some View {
        ScrollView {
            NotificationPrimingContent(onTurnOn: onTurnOn, onNotNow: onNotNow)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // As tall as the content: the medium height cut "Not now" off at the bottom of the sheet, most visibly on iPad.
        .presentationDetents(contentHeight.map { [.height($0)] } ?? [.medium])
    }
}

/// The scrolled column of `NotificationPrimingView`, also rendered by the visual regression suite
/// (`ImageRenderer` skips `ScrollView`).
struct NotificationPrimingContent: View {
    let onTurnOn: () async -> Void
    let onNotNow: () -> Void
    @State private var isRequesting = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    static let benefitSymbols = ["bubble.left.and.exclamationmark.bubble.right", "app.badge.checkmark"]

    var body: some View {
        VStack(spacing: HaloSpacing.xl) {
            Spacer(minLength: HaloSpacing.xl)
            Image(systemName: "bell.badge.fill")
                .font(.largeTitle)
                .imageScale(.large)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(HaloColor.accent)
                .accessibilityHidden(true)

            VStack(spacing: HaloSpacing.s) {
                Text("Know when it matters", bundle: .module)
                    .font(HaloTypography.title)
                    .foregroundStyle(HaloColor.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Halo only alerts you for the rooms and mentions you care about.", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: HaloSpacing.m) {
                benefitRow(
                    icon: Self.benefitSymbols[0],
                    title: String(localized: "Messages and mentions", bundle: .module),
                    detail: String(localized: "Get notified right away when someone writes to you or mentions you.", bundle: .module)
                )
                benefitRow(
                    icon: Self.benefitSymbols[1],
                    title: String(localized: "An honest unread badge", bundle: .module),
                    detail: String(localized: "Your app icon badge stays accurate and clears the moment you read on any device.", bundle: .module)
                )
            }
            .padding(HaloSpacing.l)
            .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))

            VStack(spacing: HaloSpacing.m) {
                Button {
                    guard !isRequesting else { return }
                    isRequesting = true
                    Task {
                        await onTurnOn()
                        isRequesting = false
                    }
                } label: {
                    Text(isRequesting ? String(localized: "Requesting…", bundle: .module) : String(localized: "Turn on notifications", bundle: .module))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.haloPrimary)
                .disabled(isRequesting)
                .accessibilityIdentifier("turn-on-notifications")

                Button {
                    onNotNow()
                } label: {
                    Text("Not now", bundle: .module)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.haloSecondary)
                .disabled(isRequesting)
                .accessibilityIdentifier("skip-notifications")
            }
        }
        .padding(.horizontal, HaloSpacing.xl)
        .padding(.bottom, HaloSpacing.xl)
    }

    private func benefitRow(icon: String, title: String, detail: String) -> some View {
        // At accessibility sizes the symbol goes above the text, which then gets the full width.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: HaloSpacing.s))
            : AnyLayout(HStackLayout(alignment: .top, spacing: HaloSpacing.m))
        return layout {
            PrimingBenefitIcon(symbol: icon)
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                Text(title)
                    .font(HaloTypography.bodyEmphasis)
                    .foregroundStyle(HaloColor.textPrimary)
                Text(detail)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The symbol of a benefit row, in a column as wide as the widest symbol at the current text size.
struct PrimingBenefitIcon: View {
    let symbol: String

    var body: some View {
        ZStack {
            ForEach(NotificationPrimingContent.benefitSymbols, id: \.self) { Image(systemName: $0).hidden() }
            Image(systemName: symbol)
        }
        .font(.title3)
        .symbolRenderingMode(.hierarchical)
        .foregroundStyle(HaloColor.accent)
        .accessibilityHidden(true)
    }
}
#endif
