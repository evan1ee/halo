#if canImport(SwiftUI)
import HaloDesignSystem
import Observation
import SwiftUI

/// The icons built into the app. The artwork is in the app's asset catalogue, drawn by `scripts/generate-app-icons.swift`.
public enum AppIconChoice: String, CaseIterable, Sendable, Identifiable {
    case halo, sunrise, tide, dusk, ripple

    public var id: String { rawValue }

    /// The name iOS knows the icon by; `nil` is the primary icon. Each one is also listed in `ios/project.yml`.
    public var alternateName: String? { self == .halo ? nil : "AppIcon-\(assetSuffix)" }

    public var previewAsset: String { "AppIconPreview-\(assetSuffix)" }

    /// "tide" → "Tide", as the asset catalogue spells it.
    private var assetSuffix: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    var title: String {
        switch self {
        case .halo: String(localized: "Meadow", bundle: .module)
        case .sunrise: String(localized: "Sunrise", bundle: .module)
        case .tide: String(localized: "Tide", bundle: .module)
        case .dusk: String(localized: "Dusk", bundle: .module)
        case .ripple: String(localized: "Ripple", bundle: .module)
        }
    }
}

/// The system's alternate-icon calls, supplied by the app.
public struct AppIconActions {
    public let isSupported: @MainActor () -> Bool
    public let currentName: @MainActor () -> String?
    /// `nil` restores the primary icon. `false` when iOS refused the change.
    public let setName: @MainActor (String?) async -> Bool

    public init(
        isSupported: @escaping @MainActor () -> Bool,
        currentName: @escaping @MainActor () -> String?,
        setName: @escaping @MainActor (String?) async -> Bool
    ) {
        self.isSupported = isSupported
        self.currentName = currentName
        self.setName = setName
    }
}

@MainActor @Observable
final class AppIconViewModel {
    enum Outcome: Equatable { case changed, failed }

    private let actions: AppIconActions
    let isSupported: Bool
    /// Read from iOS, which keeps the choice across launches; Halo stores no copy that could disagree.
    /// `nil` when the set icon is one this build no longer has.
    private(set) var current: AppIconChoice?
    private(set) var preview: AppIconChoice
    private(set) var isApplying = false
    private(set) var outcome: Outcome?

    init(actions: AppIconActions) {
        self.actions = actions
        isSupported = actions.isSupported()
        let current = Self.choice(named: actions.currentName())
        self.current = current
        preview = current ?? .halo
    }

    static func choice(named name: String?) -> AppIconChoice? {
        AppIconChoice.allCases.first { $0.alternateName == name }
    }

    var canApply: Bool { isSupported && !isApplying && preview != current }

    func select(_ choice: AppIconChoice) {
        guard !isApplying else { return }
        preview = choice
        outcome = nil
    }

    func apply() async {
        guard canApply else { return }
        let choice = preview
        isApplying = true
        outcome = nil
        let accepted = await actions.setName(choice.alternateName)
        // What iOS reports wins, whatever the call said.
        current = Self.choice(named: actions.currentName())
        outcome = accepted && current == choice ? .changed : .failed
        isApplying = false
    }
}

/// Settings → Appearance & Effects → App icon: tap an icon to preview it, then use it.
struct AppIconSettingsView: View {
    @State private var model: AppIconViewModel
    @Environment(\.dynamicTypeSize) private var typeSize

    init(actions: AppIconActions) {
        _model = State(initialValue: AppIconViewModel(actions: actions))
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 140 : 96), spacing: HaloSpacing.m)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: HaloSpacing.l) {
                header
                LazyVGrid(columns: columns, spacing: HaloSpacing.l) {
                    ForEach(AppIconChoice.allCases) { tile($0) }
                }
                .disabled(!model.isSupported || model.isApplying)
            }
            .padding(HaloSpacing.l)
        }
        .background(HaloColor.bgSecondary)
        .settingsSubpageChrome(title: String(localized: "App icon", bundle: .module))
        .sensoryFeedback(trigger: model.outcome) { _, outcome in
            switch outcome {
            case .changed: .success
            case .failed: .error
            case nil: nil
            }
        }
        .onChange(of: model.outcome) { _, outcome in
            if let outcome { AccessibilityNotification.Announcement(message(outcome)).post() }
        }
    }

    private var header: some View {
        VStack(spacing: HaloSpacing.s) {
            AppIconImage(choice: model.preview, size: 128)
                .accessibilityHidden(true)
            Text(model.preview.title)
                .font(HaloTypography.headline)
                .foregroundStyle(HaloColor.textPrimary)
            Button {
                Task { await model.apply() }
            } label: {
                HStack(spacing: HaloSpacing.s) {
                    if model.isApplying {
                        ProgressView().controlSize(.small)
                    }
                    if model.preview == model.current {
                        Text("Current icon", bundle: .module)
                    } else {
                        Text("Use this icon", bundle: .module)
                    }
                }
            }
            .buttonStyle(.haloPrimary)
            .disabled(!model.canApply)
            .accessibilityIdentifier("app-icon-apply")
            if let status {
                Text(status)
                    .font(HaloTypography.meta)
                    .foregroundStyle(statusColor)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("app-icon-status")
            }
        }
    }

    private var statusColor: Color {
        if !model.isSupported { return HaloColor.textSecondary }
        switch model.outcome {
        case .changed: return HaloColor.success
        case .failed: return HaloColor.danger
        case nil: return HaloColor.textPrimary
        }
    }

    private var status: String? {
        if !model.isSupported { return String(localized: "This device doesn't support changing the app icon.", bundle: .module) }
        return model.outcome.map(message)
    }

    private func message(_ outcome: AppIconViewModel.Outcome) -> String {
        switch outcome {
        case .changed: String(localized: "App icon changed.", bundle: .module)
        case .failed: String(localized: "The app icon couldn't be changed. Try again.", bundle: .module)
        }
    }

    private func tile(_ choice: AppIconChoice) -> some View {
        let previewed = choice == model.preview
        let active = choice == model.current
        return Button { model.select(choice) } label: {
            VStack(spacing: HaloSpacing.xs) {
                AppIconImage(choice: choice, size: 72)
                    .padding(HaloSpacing.xxs)
                    .overlay {
                        RoundedRectangle(cornerRadius: HaloRadius.bubble)
                            .strokeBorder(previewed ? HaloColor.accent : .clear, lineWidth: 3)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if active {
                            Image(systemName: "checkmark.circle.fill")
                                .font(HaloTypography.headline)
                                .foregroundStyle(HaloColor.onAccent, HaloColor.accent)
                        }
                    }
                Text(choice.title)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(choice.title)
        .accessibilityValue(active ? String(localized: "Current icon", bundle: .module) : "")
        .accessibilityAddTraits(previewed ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("app-icon-\(choice.rawValue)")
    }
}

/// An icon the way the Home Screen rounds it, with a hairline so a white one still has an edge.
private struct AppIconImage: View {
    let choice: AppIconChoice
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        Image(choice.previewAsset, bundle: .main)
            .resizable()
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay { shape.strokeBorder(HaloColor.textSecondary.opacity(0.25), lineWidth: 1) }
    }
}
#endif
