import HaloApplication
import HaloDomain
import HaloFoundation
import SwiftUI

/// `matrix.to` and `matrix:` links, from messages and from other apps.
struct MatrixLinksModifier: ViewModifier {
    let root: AppRoot
    let openRoom: (RoomID, EventID?) -> Void
    let previewRoom: (String, EventID?) -> Void

    func body(content: Content) -> some View {
        content
        .onOpenURL { url in Task { await root.matrixLinks.handle(url) } }
        // A tap on a `matrix.to` link in a message stays in Halo; a web link goes to the system.
        .environment(\.openURL, OpenURLAction { url in
            guard MatrixLink.parse(url) != nil else { return .systemAction }
            Task { await root.matrixLinks.handle(url) }
            return .handled
        })
        .task { root.matrixLinks.open = { room, event in openRoom(room, event) } }
        // Room links open the full room lifecycle preview sheet (public, knock, invite-only, banned, left).
        .onChange(of: root.matrixLinks.prompt) { _, prompt in
            if case .join(let address, let event) = prompt {
                root.matrixLinks.cancel()
                previewRoom(address, event)
            }
        }
        .alert(
            matrixLinkTitle,
            isPresented: Binding(get: {
                if case .startChat = root.matrixLinks.prompt { return true }
                return false
            }, set: { if !$0 { root.matrixLinks.cancel() } }),
            presenting: root.matrixLinks.prompt
        ) { prompt in
            Button(matrixLinkAction(prompt)) { Task { await root.matrixLinks.confirm() } }
                .accessibilityIdentifier("matrix-link-confirm")
            Button("Cancel", role: .cancel) { root.matrixLinks.cancel() }
        } message: { prompt in Text(matrixLinkMessage(prompt)) }
        .alert(
            "Couldn't open the link",
            isPresented: Binding(get: { root.matrixLinks.failure != nil }, set: { if !$0 { root.matrixLinks.dismissFailure() } })
        ) {
            Button("OK", role: .cancel) { root.matrixLinks.dismissFailure() }
        } message: { Text(root.matrixLinks.failure ?? "") }
    }

    private var matrixLinkTitle: String {
        switch root.matrixLinks.prompt {
        case .join: String(localized: "Join this room?")
        case .startChat: String(localized: "Start a chat?")
        case nil: ""
        }
    }

    private func matrixLinkAction(_ prompt: MatrixLinkCoordinator.Prompt) -> String {
        switch prompt {
        case .join: String(localized: "Join")
        case .startChat: String(localized: "Start chat")
        }
    }

    private func matrixLinkMessage(_ prompt: MatrixLinkCoordinator.Prompt) -> String {
        switch prompt {
        case .join(let address, _): String(localized: "A link wants you to join \(address). Only join rooms you trust.")
        case .startChat(let user): String(localized: "A link wants you to chat with \(user.rawValue). They get an invitation if you haven't talked before.")
        }
    }
}
