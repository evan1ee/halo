#if canImport(SwiftUI)
import Foundation
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation
import SwiftUI

/// Callbacks connecting Settings → Storage to `StorageCoordinator`.
public struct StorageSettingsActions: Sendable {
    public let loadSizes: @Sendable () async throws(HaloError) -> StoreSizeBreakdown
    public let clearMediaCache: @Sendable () async throws(HaloError) -> MediaCacheClearResult
    public let applyRetention: @Sendable (MediaCacheRetention) async throws(HaloError) -> Void

    public init(
        loadSizes: @escaping @Sendable () async throws(HaloError) -> StoreSizeBreakdown,
        clearMediaCache: @escaping @Sendable () async throws(HaloError) -> MediaCacheClearResult,
        applyRetention: @escaping @Sendable (MediaCacheRetention) async throws(HaloError) -> Void
    ) {
        self.loadSizes = loadSizes
        self.clearMediaCache = clearMediaCache
        self.applyRetention = applyRetention
    }
}

/// View model for Settings → Storage: store size breakdown, media cache clearing, and retention policy.
@MainActor @Observable
public final class StorageSettingsViewModel {
    public enum LoadState: Equatable {
        case loading
        case loaded(StoreSizeBreakdown)
        case failed(String)
    }

    public private(set) var state: LoadState = .loading
    public private(set) var isClearing = false
    public private(set) var isUpdatingRetention = false
    public private(set) var statusMessage: String?
    public private(set) var errorMessage: String?

    public var retention: MediaCacheRetention {
        preferences.mediaCacheRetention
    }

    private let actions: StorageSettingsActions
    private let preferences: PreferencesStore

    public init(actions: StorageSettingsActions, preferences: PreferencesStore) {
        self.actions = actions
        self.preferences = preferences
    }

    public func load() async {
        state = .loading
        errorMessage = nil
        do {
            let breakdown = try await actions.loadSizes()
            state = .loaded(breakdown)
        } catch {
            state = .failed(String(localized: "Storage sizes couldn't be read.", bundle: .module))
        }
    }

    /// Clears only cached media (never keys, drafts, or unsent messages) and updates the displayed sizes.
    public func clearMediaCache() async {
        guard !isClearing else { return }
        isClearing = true
        statusMessage = nil
        errorMessage = nil
        defer { isClearing = false }
        do {
            let result = try await actions.clearMediaCache()
            state = .loaded(result.breakdown)
            if result.freedBytes > 0 {
                statusMessage = String(localized: "Cleared \(Self.formatBytes(result.freedBytes)) from the media cache.", bundle: .module)
            } else {
                statusMessage = String(localized: "Media cache is already empty.", bundle: .module)
            }
        } catch {
            errorMessage = String(localized: "The media cache couldn't be cleared. Try again.", bundle: .module)
        }
    }

    /// Persists and applies a new media cache retention policy, reverting on failure.
    public func setRetention(_ next: MediaCacheRetention) async {
        let previous = preferences.mediaCacheRetention
        guard next != previous, !isUpdatingRetention else { return }
        isUpdatingRetention = true
        statusMessage = nil
        errorMessage = nil
        preferences.mediaCacheRetention = next
        defer { isUpdatingRetention = false }
        do {
            try await actions.applyRetention(next)
        } catch {
            preferences.mediaCacheRetention = previous
            errorMessage = String(localized: "That retention setting couldn't be applied. Try again.", bundle: .module)
        }
    }

    public static func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }
}

public struct StorageSettingsSection: View {
    @State private var model: StorageSettingsViewModel
    @State private var confirmingClear = false
    @State private var selectedMaxSize: MediaCacheSizeLimit
    @State private var selectedExpiry: MediaCacheExpiry

    public init(actions: StorageSettingsActions, preferences: PreferencesStore) {
        _model = State(initialValue: StorageSettingsViewModel(actions: actions, preferences: preferences))
        _selectedMaxSize = State(initialValue: preferences.mediaCacheRetention.maxSize)
        _selectedExpiry = State(initialValue: preferences.mediaCacheRetention.expiry)
    }

    init(model: StorageSettingsViewModel) {
        _model = State(initialValue: model)
        _selectedMaxSize = State(initialValue: model.retention.maxSize)
        _selectedExpiry = State(initialValue: model.retention.expiry)
    }

    public var body: some View {
        Section {
            sectionRows
        } header: {
            Text("Storage", bundle: .module)
        } footer: {
            Text(footerText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task {
            if case .loading = model.state {
                await model.load()
            }
        }
        .onChange(of: model.retention) { _, updated in
            if selectedMaxSize != updated.maxSize { selectedMaxSize = updated.maxSize }
            if selectedExpiry != updated.expiry { selectedExpiry = updated.expiry }
        }
        .haloFeedback(.success, trigger: model.statusMessage)
        .haloFeedback(.failure, trigger: model.errorMessage)
        .alert(String(localized: "Clear media cache?", bundle: .module), isPresented: $confirmingClear) {
            Button(String(localized: "Clear cache", bundle: .module), role: .destructive) {
                Task { await model.clearMediaCache() }
            }
            .accessibilityIdentifier("confirm-clear-cache")
            Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
        } message: {
            Text("Cached photos, videos and files will be removed and downloaded again when needed. Your encryption keys, drafts and unsent messages are never touched.", bundle: .module)
        }
    }

    @ViewBuilder
    var sectionRows: some View {
        switch model.state {
        case .loading:
            HStack(spacing: HaloSpacing.s) {
                ProgressView()
                Text("Calculating storage…", bundle: .module)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.textSecondary)
            }
            .accessibilityIdentifier("storage-loading")
        case .failed(let message):
            VStack(alignment: .leading, spacing: HaloSpacing.xs) {
                Text(message)
                    .font(HaloTypography.body)
                    .foregroundStyle(HaloColor.danger)
                    .fixedSize(horizontal: false, vertical: true)
                Button(String(localized: "Try again", bundle: .module)) { Task { await model.load() } }
                    .font(HaloTypography.meta.weight(.medium))
                    .accessibilityIdentifier("storage-retry")
            }
        case .loaded(let breakdown):
            StorageUsageBarRow(breakdown: breakdown)
            sizeRow(title: String(localized: "Media cache", bundle: .module), bytes: breakdown.mediaCacheBytes, tone: .amber, id: "storage-media-cache")
            sizeRow(title: String(localized: "Messages & room state", bundle: .module), bytes: breakdown.messagesBytes, tone: .blue, id: "storage-messages")
            sizeRow(title: String(localized: "Halo database", bundle: .module), bytes: breakdown.haloDatabaseBytes, tone: .violet, id: "storage-halo-db")
            sizeRow(title: String(localized: "Encryption keys", bundle: .module), bytes: breakdown.cryptoKeysBytes, tone: .green, id: "storage-crypto-keys")
        }

        Picker(String(localized: "Keep media up to", bundle: .module), selection: $selectedMaxSize) {
            ForEach(MediaCacheSizeLimit.allCases) { limit in
                Text(limit.title).tag(limit)
            }
        }
        .disabled(model.isUpdatingRetention || model.isClearing)
        .accessibilityIdentifier("storage-retention-size")
        .onChange(of: selectedMaxSize) { _, next in
            let policy = MediaCacheRetention(maxSize: next, expiry: selectedExpiry)
            guard policy != model.retention else { return }
            Task { await model.setRetention(policy) }
        }

        Picker(String(localized: "Remove unused media after", bundle: .module), selection: $selectedExpiry) {
            ForEach(MediaCacheExpiry.allCases) { expiry in
                Text(expiry.title).tag(expiry)
            }
        }
        .disabled(model.isUpdatingRetention || model.isClearing)
        .accessibilityIdentifier("storage-retention-expiry")
        .onChange(of: selectedExpiry) { _, next in
            let policy = MediaCacheRetention(maxSize: selectedMaxSize, expiry: next)
            guard policy != model.retention else { return }
            Task { await model.setRetention(policy) }
        }

        Button(role: .destructive) {
            confirmingClear = true
        } label: {
            HStack(spacing: HaloSpacing.s) {
                Text(model.isClearing ? String(localized: "Clearing media cache…", bundle: .module) : String(localized: "Clear media cache", bundle: .module))
                if model.isClearing {
                    Spacer()
                    ProgressView().controlSize(.small)
                }
            }
        }
        .disabled(model.isClearing || model.isUpdatingRetention)
        .accessibilityIdentifier("clear-cache")

        if let error = model.errorMessage {
            Text(error)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.danger)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("storage-error")
        } else if let status = model.statusMessage {
            Text(status)
                .font(HaloTypography.caption)
                .foregroundStyle(HaloColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("storage-status")
        }
    }

    @ViewBuilder
    private func sizeRow(title: String, bytes: Int64, tone: FeatureIconTone, id: String) -> some View {
        StorageSizeRow(title: title, formatted: StorageSettingsViewModel.formatBytes(bytes), tone: tone, identifier: id)
    }

    private var footerText: String {
        String(localized: "Media cache holds downloaded photos, videos and files. Older or excess cached media is trimmed automatically according to your limits. Clearing the media cache never touches encryption keys, drafts or unsent messages.", bundle: .module)
    }
}

private struct StorageUsageBarRow: View {
    let breakdown: StoreSizeBreakdown

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    private var contrast: ColorSchemeContrast {
        HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
    }

    private var totalBytes: Int64 {
        max(0, breakdown.mediaCacheBytes)
            + max(0, breakdown.messagesBytes)
            + max(0, breakdown.haloDatabaseBytes)
            + max(0, breakdown.cryptoKeysBytes)
    }

    var body: some View {
        let dark = colorScheme == .dark
        let highContrast = contrast == .increased
        let mediaTone: FeatureIconTone = .amber
        let messagesTone: FeatureIconTone = .blue
        let dbTone: FeatureIconTone = .violet
        let keysTone: FeatureIconTone = .green
        let segments: [(Int64, Color)] = [
            (max(0, breakdown.mediaCacheBytes), mediaTone.foregroundColor(dark: dark, highContrast: highContrast)),
            (max(0, breakdown.messagesBytes), messagesTone.foregroundColor(dark: dark, highContrast: highContrast)),
            (max(0, breakdown.haloDatabaseBytes), dbTone.foregroundColor(dark: dark, highContrast: highContrast)),
            (max(0, breakdown.cryptoKeysBytes), keysTone.foregroundColor(dark: dark, highContrast: highContrast)),
        ]
        let total = max(1, Double(totalBytes))

        VStack(alignment: .leading, spacing: HaloSpacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("Total on device", bundle: .module)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                Spacer()
                Text(StorageSettingsViewModel.formatBytes(totalBytes))
                    .font(HaloTypography.headline)
                    .foregroundStyle(HaloColor.textPrimary)
            }

            GeometryReader { proxy in
                let width = max(0, proxy.size.width)
                HStack(spacing: HaloSpacing.xxs) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        if segment.0 > 0 {
                            let fraction = CGFloat(Double(segment.0) / total)
                            RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                                .fill(segment.1)
                                .frame(width: max(4, width * fraction))
                        }
                    }
                    if totalBytes == 0 {
                        RoundedRectangle(cornerRadius: HaloRadius.small, style: .continuous)
                            .fill(HaloColor.bgSecondary)
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())
            .accessibilityHidden(true)
        }
        .padding(.vertical, HaloSpacing.xxs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("storage-total")
    }
}

private struct StorageSizeRow: View {
    let title: String
    let formatted: String
    let tone: FeatureIconTone
    let identifier: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var systemContrast
    @Environment(\.haloColorSchemeContrastOverride) private var overrideContrast

    private var dotColor: Color {
        let contrast = HaloAccessibility.colorSchemeContrast(environment: systemContrast, override: overrideContrast)
        return tone.foregroundColor(dark: colorScheme == .dark, highContrast: contrast == .increased)
    }

    var body: some View {
        let titleLabel = HStack(spacing: HaloSpacing.s) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(title)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: HaloSpacing.xxs) {
                titleLabel
                Text(formatted)
                    .font(HaloTypography.meta)
                    .foregroundStyle(HaloColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
        } else {
            LabeledContent {
                Text(formatted)
                    .monospacedDigit()
            } label: {
                titleLabel
            }
            .accessibilityIdentifier(identifier)
        }
    }
}
#endif
