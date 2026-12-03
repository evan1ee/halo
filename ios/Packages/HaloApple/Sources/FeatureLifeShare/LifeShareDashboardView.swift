import CoreLocation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import HaloLifeRendering
import MapKit
import SwiftUI

/// LifeShare's home (LIFESHARE §5): today's signals as the cards others would see, each with Share; the daily recap;
/// the current location through Halo's existing location message; what was shared recently.
public struct LifeShareDashboardView: View {
    @Bindable var model: LifeShareViewModel
    @State private var showingSettings = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let onClose: (@MainActor () -> Void)?

    /// - Parameter onClose: set when shown as a sheet from a chat (D162): adds Done, and closes after a share to that chat.
    public init(model: LifeShareViewModel, onClose: (@MainActor () -> Void)? = nil) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: HaloSpacing.xl) {
                intro
                if model.access == .notRequested { ConnectHealthCard { Task { await model.connectHealth() } } }
                if model.access == .unavailable { unavailableNote }
                if model.access == .requested { healthSections }
                if model.showsLocation { LocationSection(model: model) }
                if model.showsRecent { recentSection }
            }
            .padding(.horizontal, HaloSpacing.l)
            .padding(.vertical, HaloSpacing.m)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(HaloColor.bgPrimary)
        .navigationTitle(Text("LifeShare", bundle: .module))
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Done", bundle: .module)) { onClose() }
                        .accessibilityIdentifier("lifeshare-done")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingSettings = true } label: {
                    Label(String(localized: "LifeShare Settings", bundle: .module), systemImage: "slider.horizontal.3")
                }
                .accessibilityIdentifier("lifeshare-settings")
            }
        }
        .refreshable { await model.load(refresh: true) }
        .task { await model.load() }
        .sheet(item: $model.draft) { _ in LifeShareComposeSheet(model: model) }
        .sheet(isPresented: $showingSettings) {
            NavigationStack { LifeShareSettingsView(model: model) }
        }
        .safeAreaInset(edge: .bottom) {
            if let notice = model.notice {
                NoticeBanner(notice: notice) { model.notice = nil }
                    .padding(.horizontal, HaloSpacing.l)
                    .padding(.bottom, HaloSpacing.s)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(HaloMotion.standard(reduceMotion: reduceMotion), value: model.notice)
        .onChange(of: model.targetShareCount) { onClose?() }
        .accessibilityIdentifier("lifeshare-dashboard")
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.xs) {
            Text("Today · \(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
            if let target = model.target {
                Text("Share your day with \(target.name). You see exactly what they'll see before you send it.", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
            } else {
                Text("Share your day with the people you choose. You see exactly what they'll see before you send it.", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textPrimary)
            }
        }
    }

    private var unavailableNote: some View {
        Label {
            if model.showsLocation {
                Text("Apple Health isn't available on this device. You can still share your location.", bundle: .module)
            } else {
                Text("Apple Health isn't available on this device.", bundle: .module)
            }
        } icon: {
            Image(systemName: "heart.slash")
        }
        .font(HaloTypography.meta)
        .foregroundStyle(HaloColor.textSecondary)
    }

    @ViewBuilder private var healthSections: some View {
        if model.isLoading, model.overview == nil {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        } else if let overview = model.overview, overview.isEmpty, overview.failed.isEmpty {
            emptyState
        } else if let overview = model.overview {
            signalSection(.sleep, snapshot: overview.sleep, failed: overview.failed.contains(.sleep),
                          empty: String(localized: "No sleep recorded for last night yet.", bundle: .module))
            signalSection(.activity, snapshot: overview.activity, failed: overview.failed.contains(.activity),
                          empty: String(localized: "No activity recorded today yet.", bundle: .module))
            workoutsSection(overview)
            recapSection(overview)
        }
    }

    private func header(_ signal: LifeSignal) -> some View {
        Label {
            Text(LifeSignalStyle(signal).title)
        } icon: {
            Image(systemName: LifeSignalStyle(signal).iconName).foregroundStyle(LifeSignalStyle(signal).accent)
        }
        .font(HaloTypography.headline)
        .foregroundStyle(HaloColor.textPrimary)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func signalSection(_ signal: LifeSignal, snapshot: LifeSnapshot?, failed: Bool, empty: String) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            header(signal)
            if let snapshot {
                LifeCardView(content: .snapshot(snapshot), isOwn: true)
                shareButton(signal) { model.beginShare(snapshot) }
            } else {
                Text(failed ? String(localized: "Couldn't read Apple Health. Pull to try again.", bundle: .module) : empty)
                    .font(HaloTypography.meta)
                    .foregroundStyle(failed ? HaloColor.warning : HaloColor.textSecondary)
            }
        }
    }

    @ViewBuilder
    private func workoutsSection(_ overview: LifeOverview) -> some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            header(.workout)
            if overview.workouts.isEmpty {
                Text(overview.failed.contains(.workout)
                     ? String(localized: "Couldn't read Apple Health. Pull to try again.", bundle: .module)
                     : String(localized: "No workouts finished today yet.", bundle: .module))
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            ForEach(overview.workouts, id: \.id) { workout in
                LifeCardView(content: .snapshot(workout), isOwn: true)
                shareButton(.workout) { model.beginShare(workout) }
            }
        }
    }

    @ViewBuilder
    private func recapSection(_ overview: LifeOverview) -> some View {
        if !overview.isEmpty {
            VStack(alignment: .leading, spacing: HaloSpacing.s) {
                header(.recap)
                Text("Last night's sleep, today's activity and workouts in one card.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                TextField(String(localized: "Add a place (optional)", bundle: .module), text: $model.place)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier("lifeshare-recap-place")
                shareButton(.recap) { Task { await model.beginShareRecap() } }
            }
        }
    }

    private func shareButton(_ signal: LifeSignal, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(String(localized: "Preview & Share", bundle: .module), systemImage: "square.and.arrow.up")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .disabled(!model.canShare(signal))
        .accessibilityHint(model.canShare(signal) ? "" : String(localized: "Turned off in LifeShare settings", bundle: .module))
        .accessibilityIdentifier("lifeshare-share-\(signal.rawValue)")
    }

    /// Nothing recorded at all (or read access declined, which HealthKit doesn't reveal, FR-H3): one calm state, not three.
    private var emptyState: some View {
        VStack(spacing: HaloSpacing.m) {
            HStack(spacing: HaloSpacing.m) {
                ForEach([LifeSignal.sleep, .activity, .workout], id: \.self) { signal in
                    Image(systemName: LifeSignalStyle(signal).iconName)
                        .font(HaloTypography.headline)
                        .foregroundStyle(LifeSignalStyle(signal).accent)
                        .frame(width: 44, height: 44)
                        .background(LifeSignalStyle(signal).accent.opacity(0.14), in: Circle())
                }
            }
            .accessibilityHidden(true)
            Text("Nothing to share yet", bundle: .module)
                .font(HaloTypography.headline)
                .foregroundStyle(HaloColor.textPrimary)
            Text("Sleep, activity and workouts appear here once Apple Health has them for today.", bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
                .multilineTextAlignment(.center)
            Text("Expected data? Check that Halo may read it: Health app → your profile → Privacy → Apps → Halo.", bundle: .module)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
                .multilineTextAlignment(.center)
            Button { Task { await model.load(refresh: true) } } label: {
                Label(String(localized: "Check again", bundle: .module), systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("lifeshare-refresh")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, HaloSpacing.xl)
        .padding(.horizontal, HaloSpacing.l)
        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.bubble, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lifeshare-empty")
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Text("Recently shared", bundle: .module)
                .font(HaloTypography.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(model.recent, id: \.self) { record in
                HStack(spacing: HaloSpacing.s) {
                    if let signal = record.snapshotID.signal {
                        Image(systemName: LifeSignalStyle(signal).iconName).foregroundStyle(LifeSignalStyle(signal).accent).frame(width: 24)
                        Text(LifeSignalStyle(signal).title).font(HaloTypography.body)
                    }
                    Text(model.roomName(record.room))
                        .font(HaloTypography.body)
                        .foregroundStyle(HaloColor.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: HaloSpacing.s)
                    if record.origin == .automatic {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(HaloColor.textSecondary)
                            .accessibilityLabel(Text("Shared automatically", bundle: .module))
                    }
                    Text(record.sentAt, format: .relative(presentation: .named))
                        .font(HaloTypography.meta)
                        .foregroundStyle(HaloColor.textSecondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// "Connect Apple Health": what is read, and that reading isn't sharing (FR-H1, FR-P6).
struct ConnectHealthCard: View {
    let connect: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.m) {
            Label {
                Text("Connect Apple Health", bundle: .module).font(HaloTypography.headline)
            } icon: {
                Image(systemName: "heart.text.square.fill").foregroundStyle(HaloColor.danger)
            }
            Text("""
                Halo reads sleep, steps, distance, active energy, exercise, workouts and heart rate during workouts. \
                It never writes to Health, and nothing is shared until you preview it and choose a chat.
                """, bundle: .module)
                .font(HaloTypography.meta)
                .foregroundStyle(HaloColor.textSecondary)
            Button(action: connect) {
                Text("Connect Apple Health", bundle: .module).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("lifeshare-connect-health")
        }
        .padding(HaloSpacing.l)
        .background(HaloColor.bgSecondary, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
    }
}

/// The current location, sent as Halo's existing `m.location` message (the same as the attachment panel's Location tab).
struct LocationSection: View {
    let model: LifeShareViewModel
    @State private var current: CLLocation?
    @State private var denied = false
    @State private var locating = false

    var body: some View {
        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            Label {
                Text("Location", bundle: .module)
            } icon: {
                Image(systemName: "location.fill").foregroundStyle(HaloColor.accent)
            }
            .font(HaloTypography.headline)
            .accessibilityAddTraits(.isHeader)
            if let current {
                Map(initialPosition: .region(MKCoordinateRegion(center: current.coordinate, latitudinalMeters: 800, longitudinalMeters: 800)),
                    interactionModes: []) {
                    UserAnnotation()
                }
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
                .accessibilityLabel(Text("Map of your current location", bundle: .module))
                Button {
                    model.beginShare(location: OutgoingLocation(latitude: current.coordinate.latitude, longitude: current.coordinate.longitude,
                                                                accuracy: current.horizontalAccuracy, isOwnLocation: true))
                } label: {
                    Label(String(localized: "Preview & Share", bundle: .module), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("lifeshare-share-location")
            } else if denied {
                Text("Location access is off for Halo. Turn it on in Settings to share where you are.", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
            } else {
                Button { locating = true } label: {
                    Label(String(localized: "Use my current location", bundle: .module), systemImage: "location").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(locating)
                .accessibilityIdentifier("lifeshare-locate")
            }
        }
        .task(id: locating) {
            guard locating else { return }
            // Location is asked for only when the person taps; one fix, then the updates stop.
            let session = CLServiceSession(authorization: .whenInUse)
            defer {
                session.invalidate()
                locating = false
            }
            do {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if update.authorizationDenied || update.authorizationDeniedGlobally {
                        denied = true
                        return
                    }
                    if let location = update.location {
                        current = location
                        return
                    }
                }
            } catch {}
        }
    }
}

struct NoticeBanner: View {
    let notice: LifeShareViewModel.Notice
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: HaloSpacing.s) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text(notice.text).font(HaloTypography.meta).foregroundStyle(HaloColor.textPrimary)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(HaloTypography.captionEmphasis)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Dismiss", bundle: .module))
        }
        .padding(HaloSpacing.m)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: HaloRadius.medium, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lifeshare-notice")
        .task(id: notice.id) {
            try? await Task.sleep(for: .seconds(4))  // best-effort: cancelled when the notice changes
            if !Task.isCancelled { dismiss() }
        }
    }

    private var symbol: String {
        switch notice.kind {
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .failure: "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch notice.kind {
        case .success: HaloColor.success
        case .info: HaloColor.accent
        case .failure: HaloColor.warning
        }
    }
}
