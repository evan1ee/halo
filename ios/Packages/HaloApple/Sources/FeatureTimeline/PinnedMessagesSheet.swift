#if canImport(SwiftUI)
import HaloDesignSystem
import HaloDomain
import SwiftUI

/// Bottom sheet listing all pinned messages in the room with tap-to-jump and swipe-to-unpin.
struct PinnedMessagesSheet: View {
    let model: TimelineViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let pins = model.pinnedMessages
        NavigationStack {
            Group {
                if pins.isEmpty {
                    EmptyState(
                        icon: "pin.slash",
                        title: String(localized: "No pinned messages", bundle: .module),
                        message: String(localized: "Long-press any message to pin it here.", bundle: .module)
                    )
                } else {
                    List {
                        ForEach(pins) { pin in
                            Button {
                                dismiss()
                                Task { await model.navigation.jump(toEvent: pin.eventID) }
                            } label: {
                                HStack(alignment: .top, spacing: HaloSpacing.s) {
                                    SenderAvatar(name: pin.sender, ref: pin.avatar, model: model, size: 34)
                                    VStack(alignment: .leading, spacing: 2) {
                                        if dynamicTypeSize.isAccessibilitySize {
                                            Text(pin.sender)
                                                .font(HaloTypography.headline)
                                                .foregroundStyle(HaloColor.textPrimary)
                                                .lineLimit(2)
                                            if let time = pin.time {
                                                Text(time)
                                                    .font(HaloTypography.caption)
                                                    .foregroundStyle(HaloColor.textSecondary)
                                            }
                                        } else {
                                            HStack(alignment: .firstTextBaseline) {
                                                Text(pin.sender)
                                                    .font(HaloTypography.headline)
                                                    .foregroundStyle(HaloColor.textPrimary)
                                                    .lineLimit(1)
                                                Spacer(minLength: HaloSpacing.s)
                                                if let time = pin.time {
                                                    Text(time)
                                                        .font(HaloTypography.caption)
                                                        .foregroundStyle(HaloColor.textSecondary)
                                                }
                                            }
                                        }
                                        Text(pin.preview)
                                            .font(HaloTypography.body)
                                            .foregroundStyle(HaloColor.textSecondary)
                                            .lineLimit(2)
                                    }
                                }
                                .padding(.vertical, HaloSpacing.xxs)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.haloPressRow)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    Task { await model.unpin(eventID: pin.eventID) }
                                } label: {
                                    Label(String(localized: "Unpin", bundle: .module), systemImage: "pin.slash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle(String(localized: "\(pins.count) Pinned Messages", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done", bundle: .module)) { dismiss() }
                }
            }
        }
        .presentationBackground(HaloColor.bgPrimary)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
#endif
