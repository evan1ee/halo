#if canImport(UIKit)
@testable import FeatureHaloBadges
import Foundation
import HaloApplication
import HaloBadgeRendering
import HaloDomain
import HaloFoundation
import HaloTestSupport
import SwiftUI
import Synchronization
import Testing
import UIKit

private final class GalleryIDs: Sendable {
    private let value = Mutex(0)
    func next() -> Int { value.withLock { $0 += 1; return $0 } }
}

/// Writes a PNG of every badge screen over a fake room when `HALO_BADGE_GALLERY_DIR` is set
/// (`TEST_RUNNER_HALO_BADGE_GALLERY_DIR` through xcodebuild). For design review only; asserts nothing else.
@MainActor
@Suite("HaloBadge screen gallery")
struct HaloBadgeScreenGalleryTests {
    // swiftlint:disable force_try
    let alice = try! UserID("@alice:x.org")
    let bob = try! UserID("@bob:x.org")
    let carol = try! UserID("@carol:x.org")
    let dana = try! UserID("@dana:x.org")
    let room = try! RoomID("!room:x.org")
    // swiftlint:enable force_try

    @Test func screens() async throws {
        guard let directory = ProcessInfo.processInfo.environment["HALO_BADGE_GALLERY_DIR"] else { return }
        let server = FakeHaloBadgeServer()
        server.join(alice, room, powerLevel: 100)
        for user in [bob, carol, dana] { server.join(user, room) }
        let ids = GalleryIDs()
        let names: [UserID: String] = [alice: "Alice Chen", bob: "Bob Rivera", carol: "Carol Ng", dana: "Dana Park"]
        func model(_ user: UserID) -> HaloBadgeRoomViewModel {
            let service = HaloBadgeService(transport: FakeHaloBadgeTransport(server: server, user: user), outbox: FakeHaloBadgeOutbox(), identities: FakeIdentityChanges(),
                                           newID: { "gallery_id_\(ids.next())" })
            return HaloBadgeRoomViewModel(service: service, room: room, environment: HaloBadgeRoomEnvironment(
                displayName: { user, _ in names[user] }, roomName: { _ in "Launch Crew" }))
        }

        let admin = model(alice)
        await admin.load()
        let catalog = HaloBadgeCatalog.entries
        for (index, description) in [(0, "Up past midnight shipping the release."), (1, "Always first to help someone stuck."), (3, "For making this room a kind place."),
                                     (7, "Here from day one.")] {
            await admin.create(name: catalog[index].suggestedName, description: description, template: catalog[index].template)
        }
        let badges = admin.activeBadges
        let owl = try #require(badges.first { $0.current.definition.name == "Night Owl" }).badgeID
        let helper = try #require(badges.first { $0.current.definition.name == "Helping Hand" }).badgeID
        let kind = try #require(badges.first { $0.current.definition.name == "Kindness" }).badgeID
        let founder = try #require(badges.first { $0.current.definition.name == "Founder" }).badgeID
        await admin.award(owl, to: [bob, carol], message: "Thank you for staying up for the launch. It went out because of you.")
        await admin.award(helper, to: [bob], message: "You unblocked half the team this week.")
        await admin.award(founder, to: [bob, dana], message: "")
        await admin.award(kind, to: [bob], message: "For how you welcomed every new member.")

        let recipient = model(bob)
        await recipient.load()
        for grant in recipient.pending where grant.badgeID != kind { await recipient.respond(.accept, to: grant) }
        let carolModel = model(carol)
        await carolModel.load()
        if let grant = carolModel.pending.first { await carolModel.respond(.decline, to: grant) }
        await admin.load()
        if let danaGrant = admin.history(of: founder).first(where: { $0.recipient == dana }) { await admin.revoke(danaGrant, reason: "Awarded by mistake") }
        await admin.load()
        await recipient.load()
        let accepted = try #require(recipient.shelf.current.first { $0.badgeID == owl })
        let pending = try #require(recipient.pending.first)

        let shots: [(String, AnyView)] = [
            ("1-collection", AnyView(NavigationStack { HaloBadgeRoomView(model: recipient) })),
            ("2-detail", AnyView(NavigationStack { HaloBadgeDetailView(model: recipient, grantID: accepted.id) })),
            ("3-pending", AnyView(NavigationStack { HaloBadgePendingView(model: recipient, grantID: pending.id) })),
            ("4-manage", AnyView(NavigationStack { HaloBadgeManageView(model: admin) })),
            ("5-badge-admin", AnyView(NavigationStack { HaloBadgeAdminView(model: admin, badgeID: founder) })),
            ("6-editor", AnyView(NavigationStack { HaloBadgeEditorView(model: admin, editing: nil) })),
            ("7-award", AnyView(NavigationStack { HaloBadgeAwardView(model: admin, badgeID: helper) })),
            ("8-review", AnyView(NavigationStack {
                HaloBadgeAwardReview(model: admin, badgeID: helper, recipients: admin.candidates(for: helper).filter { $0.id == carol || $0.id == dana },
                                     message: "For the brilliant onboarding docs.") {}
            })),
            ("9-revoke", AnyView(HaloBadgeRevokeSheet(model: admin, grant: try #require(admin.history(of: owl).first { $0.recipient == bob })))),
            ("10-member-strip", AnyView(NavigationStack { List { HaloBadgeMemberStrip(model: admin, user: bob) } })),
        ]
        for scheme in [UIUserInterfaceStyle.light, .dark] {
            for (name, view) in shots {
                let data = try await snapshot(view, style: scheme)
                let suffix = scheme == .dark ? "dark" : "light"
                try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("badge-\(name)-\(suffix).png"))
            }
        }
        // Largest accessibility text size: nothing may clip or overlap.
        for (name, view) in shots where ["1-collection", "2-detail", "3-pending", "7-award"].contains(name) {
            let data = try await snapshot(AnyView(view.environment(\.dynamicTypeSize, .accessibility3)), style: .light)
            try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("badge-\(name)-ax.png"))
        }
    }

    private func snapshot(_ view: AnyView, style: UIUserInterfaceStyle) async throws -> Data {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 852))
        window.overrideUserInterfaceStyle = style
        let host = UIHostingController(rootView: view)
        window.rootViewController = host
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(2_200))
        host.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { context in
            window.layer.render(in: context.cgContext)
        }
        window.isHidden = true
        return try #require(image.pngData())
    }
}
#endif
