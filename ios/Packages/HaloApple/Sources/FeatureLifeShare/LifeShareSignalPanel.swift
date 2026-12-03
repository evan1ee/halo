import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloLifeRendering
import SwiftUI

/// One LifeShare signal for one chat, inline in the attachment panel's Share tab (D163): the card the chat would get, then
/// Preview & Share (the preview sheet still shows exactly what is sent, FR-P3). The panel closes after a share so the new
/// card is in view; "already shared" and failures show here and keep it open.
public struct LifeShareSignalPanel: View {
    @Bindable var model: LifeShareViewModel
    private let signal: LifeSignal
    private let onShared: @MainActor () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: LifeShareViewModel, signal: LifeSignal, onShared: @escaping @MainActor () -> Void) {
        self.model = model
        self.signal = signal
        self.onShared = onShared
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: HaloSpacing.m) {
                if let notice = model.notice, notice.kind != .success {
                    NoticeBanner(notice: notice) { model.notice = nil }
                        .transition(.opacity)
                }
                content
            }
            .padding(.horizontal, HaloSpacing.l)
            .padding(.top, HaloSpacing.s)
            .padding(.bottom, 88)  // clear of the floating tab pill
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.notice)
        .task { if model.access == nil { await model.load() } }
        .sheet(item: $model.draft) { _ in LifeShareComposeSheet(model: model) }
        .onChange(of: model.targetShareCount) {
            model.notice = nil
            onShared()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lifeshare-panel-\(signal.rawValue)")
    }

    @ViewBuilder private var content: some View {
        switch model.access {
        case nil:
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        case .unavailable?:
            note(String(localized: "Apple Health isn't available on this device.", bundle: .module), symbol: "heart.slash")
        case .notRequested?:
            ConnectHealthCard { Task { await model.connectHealth() } }
        case .requested?:
            if model.isLoading, model.overview == nil {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            } else if let overview = model.overview {
                signalContent(overview)
            }
        }
    }

    @ViewBuilder private func signalContent(_ overview: LifeOverview) -> some View {
        if !model.isShareable(signal) {
            note(String(localized: "Sharing this is turned off in LifeShare settings.", bundle: .module), symbol: "nosign")
        } else if !model.canShare(signal) {
            note(String(localized: "Sharing this to this chat is turned off in LifeShare settings.", bundle: .module), symbol: "nosign")
        } else if overview.failed.contains(signal) {
            note(String(localized: "Couldn't read Apple Health.", bundle: .module), symbol: "exclamationmark.triangle", warning: true)
            refreshButton
        } else {
            switch signal {
            case .sleep: single(overview.sleep, empty: String(localized: "No sleep recorded for last night yet.", bundle: .module))
            case .activity: single(overview.activity, empty: String(localized: "No activity recorded today yet.", bundle: .module))
            case .workout: workouts(overview.workouts)
            case .recap: recap(overview)
            }
        }
    }

    @ViewBuilder private func single(_ snapshot: LifeSnapshot?, empty: String) -> some View {
        if let snapshot {
            LifeCardView(content: .snapshot(snapshot), isOwn: true)
            shareButton { model.beginShare(snapshot) }
        } else {
            emptyState(empty)
        }
    }

    @ViewBuilder private func workouts(_ workouts: [LifeSnapshot]) -> some View {
        if workouts.isEmpty {
            emptyState(String(localized: "No workouts finished today yet.", bundle: .module))
        }
        ForEach(workouts, id: \.id) { workout in
            LifeCardView(content: .snapshot(workout), isOwn: true)
            shareButton { model.beginShare(workout) }
        }
    }

    @ViewBuilder private func recap(_ overview: LifeOverview) -> some View {
        if overview.isEmpty {
            emptyState(String(localized: "Nothing recorded today yet for a recap.", bundle: .module))
        } else {
            Text("Last night's sleep, today's activity and workouts in one card.", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
                .multilineTextAlignment(.center)
            TextField(String(localized: "Add a place (optional)", bundle: .module), text: $model.place)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.words)
                .accessibilityIdentifier("lifeshare-recap-place")
            shareButton { Task { await model.beginShareRecap() } }
        }
    }

    private func shareButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(String(localized: "Preview & Share", bundle: .module), systemImage: "square.and.arrow.up")
                .font(HaloTypography.body.weight(.semibold))
                .padding(.horizontal, HaloSpacing.xs)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.regular)
        .disabled(model.isSending)
        .accessibilityIdentifier("lifeshare-share-\(signal.rawValue)")
    }

    private func emptyState(_ text: String) -> some View {
        VStack(spacing: HaloSpacing.s) {
            Image(systemName: LifeSignalStyle(signal).iconName)
                .font(HaloTypography.headline)
                .foregroundStyle(LifeSignalStyle(signal).accent)
                .frame(width: 44, height: 44)
                .background(LifeSignalStyle(signal).accent.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            Text(text)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textPrimary)
                .multilineTextAlignment(.center)
            Text("Expected data? Check that Halo may read it: Health app → your profile → Privacy → Apps → Halo.", bundle: .module)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
                .multilineTextAlignment(.center)
            refreshButton
        }
        .frame(maxWidth: .infinity)
        .padding(HaloSpacing.l)
        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lifeshare-empty")
    }

    private var refreshButton: some View {
        Button { Task { await model.load(refresh: true) } } label: {
            Label(String(localized: "Check again", bundle: .module), systemImage: "arrow.clockwise")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .accessibilityIdentifier("lifeshare-refresh")
    }

    private func note(_ text: String, symbol: String, warning: Bool = false) -> some View {
        Label { Text(text) } icon: { Image(systemName: symbol) }
            .font(HaloTypography.meta)
            .foregroundStyle(warning ? HaloColor.warning : HaloColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
