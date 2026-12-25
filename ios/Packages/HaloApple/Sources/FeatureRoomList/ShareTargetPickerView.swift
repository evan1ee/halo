#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import HaloFoundation
import SwiftUI

/// "Send to…": what another app shared, and the chats to send it to.
public struct ShareTargetPickerView: View {
    public struct Target: Identifiable, Equatable {
        public let id: RoomID
        public let name: String
        public init(id: RoomID, name: String) {
            self.id = id
            self.name = name
        }
    }

    private let model: ShareHandoffViewModel
    private let targets: [Target]
    /// Set by the share extension, where `dismiss` can't close the sheet: "Later" calls it instead.
    private let onLater: (() -> Void)?
    @State private var query = ""
    @State private var selectedTarget: RoomID?
    @Environment(\.dismiss) private var dismiss

    public init(model: ShareHandoffViewModel, targets: [Target], onLater: (() -> Void)? = nil) {
        self.model = model
        self.targets = targets
        self.onLater = onLater
    }

    private var filtered: [Target] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? targets : targets.filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    public var body: some View {
        NavigationStack {
            List {
                if let payload = model.current {
                    Section(String(localized: "Sharing", bundle: .module)) {
                        ForEach(payload.items) { item in
                            Label(item.summary, systemImage: Self.symbol(for: item.kind))
                                .lineLimit(2)
                        }
                    }
                }
                if let message = model.errorMessage {
                    Section { Text(message).foregroundStyle(HaloColor.danger).accessibilityIdentifier("shareError") }
                }
                Section(String(localized: "Send to", bundle: .module)) {
                    ForEach(filtered) { target in
                        let isSelected = selectedTarget == target.id
                        Button {
                            selectedTarget = isSelected ? nil : target.id
                        } label: {
                            HStack(spacing: HaloSpacing.m) {
                                AvatarCircle(name: target.name, imageData: nil, size: 36, showsOuterFrame: false)
                                Text(target.name)
                                    .font(HaloTypography.body)
                                    .foregroundStyle(HaloColor.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? HaloColor.accent : HaloColor.textSecondary.opacity(0.45))
                                    .accessibilityHidden(true)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.haloPressRow)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                        .disabled(model.isSending)
                    }
                    if filtered.isEmpty {
                        Text(
                            targets.isEmpty
                                ? String(localized: "No chats available.", bundle: .module)
                                : String(localized: "No chats match.", bundle: .module)
                        )
                        .foregroundStyle(HaloColor.textSecondary)
                    }
                }
            }
            .searchable(text: $query, prompt: String(localized: "Search chats", bundle: .module))
            .navigationTitle(String(localized: "Send to…", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Discard", bundle: .module), role: .destructive) { Task { await model.discard() } }
                        .disabled(model.isSending)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if model.isSending {
                        HStack(spacing: HaloSpacing.xs) {
                            Text("Sending…", bundle: .module).font(HaloTypography.meta)
                            ProgressView()
                        }
                    } else if let target = selectedTarget {
                        Button(String(localized: "Send", bundle: .module)) {
                            Task { await model.send(to: target) }
                        }
                        .font(HaloTypography.bodyEmphasis)
                        .accessibilityIdentifier("shareSendConfirm")
                    } else {
                        Button(String(localized: "Later", bundle: .module)) {
                            if let onLater { onLater() } else { dismiss() }
                        }
                    }
                }
            }
            .interactiveDismissDisabled(model.isSending)
        }
        .accessibilityIdentifier("shareTargetPicker")
    }

    private static func symbol(for kind: SharedItem.Kind) -> String {
        switch kind {
        case .text: "text.alignleft"
        case .url: "link"
        case .image: "photo"
        case .file: "doc"
        }
    }
}
#endif
