import HaloDomain
import HaloFoundation
import SwiftUI

/// Who can join the chat.
struct RoomJoinRuleView: View {
    @State private var model: RoomSettingModel<RoomJoinRule>
    private let supportsRequests: Bool

    init(port: any RoomAdminPort, room: RoomID, supportsRequests: Bool) {
        _model = State(initialValue: Self.makeModel(port: port, room: room))
        self.supportsRequests = supportsRequests
    }

    static func makeModel(port: any RoomAdminPort, room: RoomID) -> RoomSettingModel<RoomJoinRule> {
        RoomSettingModel(
            read: { () async throws(HaloError) in try await port.joinRule(of: room) },
            write: { rule async throws(HaloError) in try await port.setJoinRule(rule, in: room) })
    }

    var body: some View {
        RoomSettingPage(
            model: model, title: String(localized: "Who can join", bundle: .module), choices: Self.choices(supportsRequests: supportsRequests),
            footer: String(localized: "This doesn't affect people who are already in the chat.", bundle: .module), describe: Self.describe,
            replaceQuestion: String(localized: "Halo can show this rule but can't set it, so you couldn't get it back here.", bundle: .module))
    }

    static func choices(supportsRequests: Bool) -> [RoomSettingChoice<RoomJoinRule>] {
        [
            RoomSettingChoice(
                value: .inviteOnly, title: String(localized: "Invited people", bundle: .module),
                detail: String(localized: "Only someone who was invited can join.", bundle: .module), identifier: "join-invite"),
            RoomSettingChoice(
                value: .askToJoin, title: String(localized: "People who ask", bundle: .module),
                detail: supportsRequests
                    ? String(localized: "Anyone with the link can ask to join, and someone here has to approve.", bundle: .module)
                    : String(localized: "Not available: this chat was made with an older version that doesn't support requests.", bundle: .module),
                identifier: "join-ask", isAvailable: supportsRequests),
            RoomSettingChoice(
                value: .anyone, title: String(localized: "Anyone", bundle: .module),
                detail: String(localized: "Everyone with the link or an address can join right away.", bundle: .module), identifier: "join-anyone",
                question: .init(
                    title: String(localized: "Let anyone join?", bundle: .module),
                    message: String(localized: "People can join and read along without anyone approving it.", bundle: .module),
                    confirm: String(localized: "Let anyone join", bundle: .module))),
        ]
    }

    static func describe(_ rule: RoomJoinRule) -> String {
        switch rule {
        case .members(_, canAsk: false):
            String(localized: "Invited people, and members of a Space or another chat this one is linked to, can join.", bundle: .module)
        case .members(_, canAsk: true):
            String(localized: "Invited people, and members of a Space or another chat this one is linked to, can join. Others can ask to.", bundle: .module)
        case .inviteOnly, .askToJoin, .anyone, .unknown:
            String(localized: "This chat uses a rule Halo doesn't know. It was set in another app.", bundle: .module)
        }
    }
}
