import HaloDesignSystem
import HaloDomain
import SwiftUI

/// The settings every member shares, for people who may change them. Each row shows only with the level for it.
struct RoomManageSection: View {
    let model: RoomDetailsViewModel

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
                if state.canChangeAddresses, let server = model.ownServer {
                    NavigationLink {
                        RoomAddressesView(model: RoomAddressesModel(port: port, room: model.room, server: server))
                    } label: {
                        RoomDetailsRow(systemImage: "number", tone: .indigo, title: String(localized: "Addresses", bundle: .module))
                    }
                    .accessibilityIdentifier("roomAddresses")
                }
            }
        }
    }
}
