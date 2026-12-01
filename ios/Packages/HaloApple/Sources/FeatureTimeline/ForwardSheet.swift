#if canImport(SwiftUI)
import HaloApplication
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import Observation
import SwiftUI

/// Drives the multi-target Forward sheet with encryption-downgrade confirmation and partial-failure retry (MESSAGING FR-8, M20-6).
@MainActor @Observable
public final class ForwardViewModel {
    /// The messages being forwarded, in timeline order: one for a single message, several from multi-select (M20-16).
    public let payloads: [ForwardPayload]
    /// The first message, which is the only one of a single forward.
    public var payload: ForwardPayload { payloads[0] }
    public private(set) var sourceIsEncrypted = false
    public private(set) var targets: [ForwardTarget] = []
    public var query = ""
    public private(set) var selected: [RoomID] = []
    public private(set) var isLoadingTargets = false
    public private(set) var isSending = false
    public private(set) var encryptionWarning: String?
    public private(set) var errorMessage: String?
    public private(set) var completed = false

    @ObservationIgnored private let forwarder: ForwardCoordinator
    @ObservationIgnored private let loadTargets: @Sendable () async -> (sourceIsEncrypted: Bool, targets: [ForwardTarget])
    @ObservationIgnored private let actions = ActionGuard()
    /// After a partly failed batch: per chat, the messages (by index) still to send, so a retry never repeats one that arrived.
    @ObservationIgnored private var remaining: [RoomID: Set<Int>] = [:]

    public init(
        payload: ForwardPayload,
        forwarder: ForwardCoordinator,
        loadTargets: @escaping @Sendable () async -> (sourceIsEncrypted: Bool, targets: [ForwardTarget])
    ) {
        self.payloads = [payload]
        self.forwarder = forwarder
        self.loadTargets = loadTargets
    }

    /// Several messages, forwarded in the order given (MESSAGING FR-11, M20-16). `payloads` must not be empty.
    public init(
        payloads: [ForwardPayload],
        forwarder: ForwardCoordinator,
        loadTargets: @escaping @Sendable () async -> (sourceIsEncrypted: Bool, targets: [ForwardTarget])
    ) {
        self.payloads = payloads.isEmpty ? [.text("")] : payloads
        self.forwarder = forwarder
        self.loadTargets = loadTargets
    }

    /// Targets matching the search field.
    public var filteredTargets: [ForwardTarget] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return targets }
        return targets.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    /// Currently chosen `ForwardTarget` values in selection order.
    public var selectedTargets: [ForwardTarget] {
        let byID = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0) })
        return selected.compactMap { byID[$0] }
    }

    public var canSubmit: Bool { !selected.isEmpty && !isSending && !isLoadingTargets }

    public func load() async {
        guard targets.isEmpty, !isLoadingTargets else { return }
        isLoadingTargets = true
        let result = await loadTargets()
        sourceIsEncrypted = result.sourceIsEncrypted
        targets = result.targets
        isLoadingTargets = false
    }

    public func isSelected(_ room: RoomID) -> Bool {
        selected.contains(room)
    }

    public func toggle(_ room: RoomID) {
        guard !isSending else { return }
        errorMessage = nil
        if let idx = selected.firstIndex(of: room) {
            selected.remove(at: idx)
        } else {
            selected.append(room)
        }
    }

    /// Checks encryption policy first: warns before leaving an encrypted room, otherwise sends immediately.
    public func requestForward() async {
        guard canSubmit else { return }
        if let warning = ForwardPolicy.encryptionWarning(sourceIsEncrypted: sourceIsEncrypted, targets: selectedTargets) {
            encryptionWarning = warning
            return
        }
        await performForward()
    }

    /// Confirms forwarding after the user explicitly accepts the unencrypted-destination warning.
    public func confirmForwardLeavingEncryption() async {
        encryptionWarning = nil
        await performForward()
    }

    public func cancelEncryptionWarning() {
        encryptionWarning = nil
    }

    private func performForward() async {
        let destinations = selected
        guard !destinations.isEmpty else { return }
        if payloads.count > 1 {
            await performBatchForward(to: destinations)
            return
        }
        await actions.run("forward") {
            isSending = true
            errorMessage = nil
            defer { isSending = false }
            let outcome = await forwarder.forward(payload, to: destinations)
            if outcome.isCompleteSuccess {
                selected = []
                completed = true
                return
            }
            let failedSet = Set(outcome.failedRoomIDs)
            // Keep only failed destinations selected so tapping Forward again retries just those chats.
            selected = destinations.filter { failedSet.contains($0) }
            let byID = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0.name) })
            let failedNames = selected.compactMap { byID[$0] }
            if outcome.succeeded.isEmpty {
                let anyNetwork = outcome.failed.values.contains {
                    if case .network = $0 { return true }
                    return false
                }
                errorMessage = anyNetwork
                    ? HaloErrorCopy.message(for: .network(retryable: true), during: .forward)
                    : String(localized: "Couldn't forward to \(failedNames.isEmpty ? String(localized: "the selected chats", bundle: .module) : failedNames.joined(separator: ", ")).", bundle: .module)
            } else {
                let sentCount = outcome.succeeded.count
                let sentLabel = String(localized: "\(sentCount) chats", bundle: .module)
                let failedLabel = failedNames.isEmpty ? String(localized: "\(selected.count) remaining", bundle: .module) : failedNames.joined(separator: ", ")
                errorMessage = String(localized: "Forwarded to \(sentLabel), but couldn't send to \(failedLabel). Tap Forward to retry.", bundle: .module)
            }
        }
    }
}

extension ForwardViewModel {
    /// Forwards the selected messages to every chosen chat. A failure doesn't stop the rest; the chats that missed messages stay
    /// selected and one sentence says how many, and Forward again sends only the messages that didn't arrive.
    fileprivate func performBatchForward(to destinations: [RoomID]) async {
        await actions.run("forward") {
            isSending = true
            errorMessage = nil
            defer { isSending = false }
            let outcome = await forwarder.forward(payloads, to: destinations, only: remaining)
            if outcome.isCompleteSuccess {
                selected = []
                remaining = [:]
                completed = true
                return
            }
            remaining = outcome.failures.mapValues { Set($0.keys) }
            let failedSet = Set(outcome.failedRoomIDs)
            selected = destinations.filter { failedSet.contains($0) }
            let byID = Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0.name) })
            let failedNames = selected.compactMap { byID[$0] }.joined(separator: ", ")
            if outcome.delivered == 0 {
                let anyNetwork = outcome.failures.values.contains { $0.values.contains { if case .network = $0 { return true } else { return false } } }
                errorMessage = anyNetwork
                    ? HaloErrorCopy.message(for: .network(retryable: true), during: .forward)
                    : String(localized: "Couldn't forward the messages to \(failedNames). Tap Forward to retry.", bundle: .module)
            } else {
                errorMessage = String(localized: "Couldn't forward \(outcome.failedCount) of \(outcome.attempted) messages to \(failedNames). Tap Forward to retry the rest.", bundle: .module)
            }
        }
    }
}

/// Searchable multi-target chat picker for forwarding a message (MESSAGING FR-8, AC-M4, M20-6).
struct ForwardSheet: View {
    @State var model: ForwardViewModel
    let onDismiss: () -> Void
    /// Called once when every message arrived, before `onDismiss` (multi-select ends its selection then).
    var onCompleted: (() -> Void)?

    private var sendTitle: String {
        model.selected.count > 1 ? String(localized: "Forward (\(model.selected.count))", bundle: .module) : String(localized: "Forward", bundle: .module)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if model.payloads.count > 1 {
                        ForwardPreviewBanner(messageCount: model.payloads.count)
                    } else {
                        ForwardPreviewBanner(payload: model.payload)
                    }
                } header: {
                    if model.payloads.count > 1 {
                        Text("Messages", bundle: .module)
                    } else {
                        Text("Message", bundle: .module)
                    }
                }

                if let error = model.errorMessage {
                    Section {
                        Text(error)
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.danger)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("forward-error")
                    }
                }

                Section {
                    if model.isLoadingTargets {
                        HStack(spacing: HaloSpacing.s) {
                            ProgressView()
                            Text("Loading chats…", bundle: .module)
                                .font(HaloTypography.meta)
                                .foregroundStyle(HaloColor.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, HaloSpacing.m)
                    } else if model.filteredTargets.isEmpty {
                        Text(model.targets.isEmpty ? String(localized: "No chats available.", bundle: .module) : String(localized: "No chats match.", bundle: .module))
                            .font(HaloTypography.meta)
                            .foregroundStyle(HaloColor.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, HaloSpacing.m)
                    } else {
                        ForEach(model.filteredTargets) { target in
                            targetRow(target)
                        }
                    }
                } header: {
                    Text("Send to", bundle: .module)
                }
            }
            .searchable(text: $model.query, prompt: String(localized: "Search chats", bundle: .module))
            .navigationTitle(String(localized: "Forward", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel", bundle: .module)) { onDismiss() }
                        .disabled(model.isSending)
                        .accessibilityIdentifier("forward-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.isSending {
                        HStack(spacing: HaloSpacing.xs) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Forwarding…", bundle: .module)
                                .font(HaloTypography.caption)
                        }
                        .accessibilityLabel(String(localized: "Forwarding", bundle: .module))
                    } else {
                        Button(sendTitle) {
                            Task { await model.requestForward() }
                        }
                        .disabled(!model.canSubmit)
                        .accessibilityIdentifier("forward-send")
                    }
                }
            }
            .interactiveDismissDisabled(model.isSending)
            .alert(
                String(localized: "Forward to unencrypted chat?", bundle: .module),
                isPresented: Binding(
                    get: { model.encryptionWarning != nil },
                    set: { if !$0 { model.cancelEncryptionWarning() } }
                )
            ) {
                Button(String(localized: "Forward anyway", bundle: .module), role: .destructive) {
                    Task { await model.confirmForwardLeavingEncryption() }
                }
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {
                    model.cancelEncryptionWarning()
                }
            } message: {
                Text(model.encryptionWarning ?? "")
            }
            .task { await model.load() }
            .onChange(of: model.completed) { _, done in
                if done {
                    onCompleted?()
                    onDismiss()
                }
            }
        }
        .accessibilityIdentifier("forward-sheet")
    }

    @ViewBuilder
    private func targetRow(_ target: ForwardTarget) -> some View {
        ForwardTargetRow(
            target: target,
            selected: model.isSelected(target.id),
            leavesEncryption: model.sourceIsEncrypted && !target.isEncrypted,
            disabled: model.isSending
        ) {
            model.toggle(target.id)
        }
    }
}

/// Preview header rendered inside `ForwardSheet` (also unit-snapshotted in Light, Dark, and AX5).
struct ForwardPreviewBanner: View {
    let summary: String
    let systemImage: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(payload: ForwardPayload) {
        summary = payload.previewSummary
        systemImage = payload.systemImage
    }

    /// Several messages from multi-select (M20-16).
    init(messageCount: Int) {
        summary = String(localized: "\(messageCount) messages", bundle: .module)
        systemImage = "text.bubble"
    }

    var body: some View {
        HStack(spacing: HaloSpacing.s) {
            Image(systemName: systemImage)
                .font(HaloTypography.bodyEmphasis)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(HaloColor.accent)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
            Text(summary)
                .font(HaloTypography.body)
                .foregroundStyle(HaloColor.textPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Forwarding: \(summary)", bundle: .module))
        .accessibilityIdentifier("forward-preview")
    }
}

/// Selectable chat row rendered inside `ForwardSheet` showing encryption state and downgrade warning hint.
struct ForwardTargetRow: View {
    let target: ForwardTarget
    let selected: Bool
    let leavesEncryption: Bool
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: HaloSpacing.s) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(HaloTypography.body)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(selected ? HaloColor.accent : HaloColor.textSecondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(target.name)
                        .font(selected ? HaloTypography.bodyEmphasis : HaloTypography.body)
                        .foregroundStyle(HaloColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if leavesEncryption {
                        HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.xs) {
                            Image(systemName: "lock.open")
                                .font(HaloTypography.caption)
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                .accessibilityHidden(true)
                            Text("Not encrypted", bundle: .module)
                                .font(HaloTypography.caption)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(HaloColor.warning)
                    } else if target.isEncrypted {
                        HStack(alignment: .firstTextBaseline, spacing: HaloSpacing.xs) {
                            Image(systemName: "lock.fill")
                                .font(HaloTypography.caption)
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                .accessibilityHidden(true)
                            Text("Encrypted", bundle: .module)
                                .font(HaloTypography.caption)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(HaloColor.textSecondary)
                    }
                }
                Spacer(minLength: HaloSpacing.xs)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityLabel("\(target.name), \(target.isEncrypted ? String(localized: "encrypted", bundle: .module) : String(localized: "not encrypted", bundle: .module))")
        .accessibilityIdentifier("forward-target-\(target.id.rawValue)")
    }
}
#endif
