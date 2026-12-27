import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The settings every member shares, for people who may change them. Each row shows only with the level for it.
struct RoomManageSection: View {
    let model: RoomDetailsViewModel
    @State private var confirmingEnableEncryption = false

    var body: some View {
        let state = model.adminState
        if let port = model.admin, state.canManageSettings {
            Section(String(localized: "Manage chat", bundle: .module)) {
                if state.canChangeJoinRule {
                    NavigationLink {
                        RoomJoinRuleView(port: port, room: model.room, supportsRequests: state.supportsJoinRequests)
                    } label: {
                        RoomDetailsRow(systemImage: "door.left.hand.open", tone: .teal, title: String(localized: "Who can join", bundle: .module))
                    }
                    .accessibilityIdentifier("roomJoinRule")
                }
                if state.canChangeHistory {
                    NavigationLink {
                        RoomHistoryAccessView(port: port, room: model.room, isEncrypted: state.isEncrypted)
                    } label: {
                        RoomDetailsRow(
                            systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90", tone: .violet,
                            title: String(localized: "Earlier messages", bundle: .module))
                    }
                    .accessibilityIdentifier("roomHistoryAccess")
                }
                if state.canChangeAddresses, let server = state.ownServer {
                    NavigationLink {
                        RoomAddressesView(model: RoomAddressesModel(port: port, room: model.room, server: server))
                    } label: {
                        RoomDetailsRow(systemImage: "number", tone: .indigo, title: String(localized: "Addresses", bundle: .module))
                    }
                    .accessibilityIdentifier("roomAddresses")
                }
                if state.canChangeDirectoryListing {
                    NavigationLink {
                        RoomDirectoryListingView(port: port, room: model.room)
                    } label: {
                        RoomDetailsRow(systemImage: "globe", tone: .blue, title: String(localized: "Public directory", bundle: .module))
                    }
                    .accessibilityIdentifier("roomDirectoryListing")
                }
                if state.canEnableEncryption {
                    Button {
                        confirmingEnableEncryption = true
                    } label: {
                        HStack {
                            RoomDetailsRow(systemImage: "lock.shield", tone: .green, title: String(localized: "Turn on encryption", bundle: .module))
                            if model.isEnablingEncryption {
                                Spacer()
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .buttonStyle(.haloPressRow)
                    .disabled(model.isEnablingEncryption)
                    .accessibilityIdentifier("roomEnableEncryption")
                }
            }
            .alert(String(localized: "Turn on encryption?", bundle: .module), isPresented: $confirmingEnableEncryption) {
                Button(String(localized: "Turn on encryption", bundle: .module), role: .destructive) {
                    Task { await model.enableEncryption() }
                }
                .accessibilityIdentifier("confirmEnableEncryption")
                Button(String(localized: "Cancel", bundle: .module), role: .cancel) {}
            } message: {
                Text("Once encryption is turned on for this chat, it cannot be turned off. Older messages remain unencrypted.", bundle: .module)
            }
        }
    }
}
