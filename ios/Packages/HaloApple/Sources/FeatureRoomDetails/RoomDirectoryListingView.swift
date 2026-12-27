import HaloDomain
import HaloFoundation
import SwiftUI

/// Whether this room is listed in the homeserver's public room directory.
struct RoomDirectoryListingView: View {
    @State private var model: RoomSettingModel<RoomDirectoryVisibility>

    init(port: any RoomAdminPort, room: RoomID) {
        _model = State(initialValue: Self.makeModel(port: port, room: room))
    }

    static func makeModel(port: any RoomAdminPort, room: RoomID) -> RoomSettingModel<RoomDirectoryVisibility> {
        RoomSettingModel(
            activity: .changeRoomDirectory,
            read: { () async throws(HaloError) in try await port.directoryVisibility(of: room) },
            write: { visibility async throws(HaloError) in try await port.setDirectoryVisibility(visibility, in: room) }
        )
    }

    var body: some View {
        RoomSettingPage(
            model: model,
            title: String(localized: "Public directory", bundle: .module),
            choices: Self.choices,
            footer: String(localized: "Controls whether this chat appears when people browse public rooms on your server.", bundle: .module),
            describe: { _ in "" },
            replaceQuestion: ""
        )
    }

    static let choices: [RoomSettingChoice<RoomDirectoryVisibility>] = [
        RoomSettingChoice(
            value: .unlisted,
            title: String(localized: "Not listed", bundle: .module),
            detail: String(localized: "Hidden from your server's public room directory.", bundle: .module),
            identifier: "directory-unlisted"
        ),
        RoomSettingChoice(
            value: .listed,
            title: String(localized: "Listed in directory", bundle: .module),
            detail: String(localized: "Anyone browsing your server's public rooms can find this chat.", bundle: .module),
            identifier: "directory-listed",
            question: .init(
                title: String(localized: "Publish in room directory?", bundle: .module),
                message: String(localized: "People browsing public rooms on your server will be able to see this chat's name, topic, and member count.", bundle: .module),
                confirm: String(localized: "Publish", bundle: .module)
            )
        ),
    ]
}
