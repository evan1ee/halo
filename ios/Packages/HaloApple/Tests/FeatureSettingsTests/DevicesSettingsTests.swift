import Foundation
import HaloDomain
import HaloTestSupport
import SwiftUI
import Testing

@testable import FeatureSettings

@MainActor
@Suite("DevicesSettingsModel")
struct DevicesSettingsTests {
    final class Store: @unchecked Sendable {  // test double touched from one test at a time
        var rows: [DevicesSettingsActions.Row]? = [
            .init(id: "ME", name: "Halo (iPhone)", lastSeen: nil, isCurrent: true, trust: .verified),
            .init(id: "OLD", name: "Old phone", lastSeen: Date(timeIntervalSinceNow: -3 * 86_400), isCurrent: false, trust: .unverified),
            .init(id: "X", name: "X", lastSeen: nil, isCurrent: false, trust: .unknown),
        ]
    }

    @Test("the sessions load; the current one says so, others say when they were last seen, trust is preserved")
    func loading() async {
        let store = Store()
        let model = DevicesSettingsModel(actions: .init(load: { store.rows }))
        await model.load()
        #expect(model.loaded && model.error == nil && model.rows.count == 3)
        #expect(model.rows.map(\.trust) == [.verified, .unverified, .unknown])
        #expect(model.detail(model.rows[0]) == "This device")
        #expect(model.detail(model.rows[1]).hasPrefix("Last active "))
        #expect(model.detail(model.rows[2]) == "Last active unknown")
    }

    @Test("a failed reload keeps the list and says so; a later success clears the message")
    func failing() async {
        let store = Store()
        let model = DevicesSettingsModel(actions: .init(load: { store.rows }))
        await model.load()
        store.rows = nil
        await model.load()
        #expect(model.rows.count == 3 && model.error != nil)
        store.rows = []
        await model.load()
        #expect(model.rows.isEmpty && model.error == nil)
    }

    @Test("linking a device shows only when the server supports it and there is a screen for it; otherwise the screen says what the server needs")
    func linking() async {
        for (supported, hasScreen) in [(true, true), (false, true), (true, false)] {
            let empty: @MainActor () -> AnyView = { AnyView(EmptyView()) }
            let screen = hasScreen ? empty : nil
            let model = DevicesSettingsModel(actions: DevicesSettingsActions(load: { [] }, canLink: { supported }, makeLinkView: screen))
            #expect(!model.canLink && !model.explainsLinking, "nothing is claimed before the server answered")
            await model.load()
            #expect(model.canLink == (supported && hasScreen))
            #expect(model.explainsLinking == (!supported && hasScreen))
        }
    }
}

@MainActor
@Suite("DevicesSettingsModel rename and verify")
struct DevicesRenameAndVerifyTests {
    final class Calls: @unchecked Sendable {  // test double touched from one test at a time
        var renamed: [(String, String)] = []
        var renameResult: DevicesSettingsActions.RenameFailure?
        var startedOtherVerification = 0
        var rows: [DevicesSettingsActions.Row] = [
            .init(id: "ME", name: "Halo", lastSeen: nil, isCurrent: true, trust: .verified),
            .init(id: "OTHER", name: "iPad", lastSeen: nil, isCurrent: false, trust: .unverified),
            .init(id: "UNK", name: "Web", lastSeen: nil, isCurrent: false, trust: .unknown),
        ]
    }

    @Test("rename trims, reloads on success, validates locally, and surfaces forbidden/failed messages")
    func renameFlows() async {
        let calls = Calls()
        let port = FakeAccountPagePort([.devices: URL(string: "https://account.example/?action=devices")!])
        let model = DevicesSettingsModel(actions: .init(
            load: { calls.rows },
            canSignOut: { false },
            rename: { id, name in
                calls.renamed.append((id, name))
                if calls.renameResult == nil, let idx = calls.rows.firstIndex(where: { $0.id == id }) {
                    let row = calls.rows[idx]
                    calls.rows[idx] = .init(id: row.id, name: name, lastSeen: row.lastSeen, isCurrent: row.isCurrent, trust: row.trust)
                }
                return calls.renameResult
            },
            accountPage: AccountPageActions(port: port, show: { _ in })
        ))
        await model.load()
        #expect(model.canRename)

        await model.confirmRename("ME", displayName: "   ")
        await model.confirmRename("ME", displayName: String(repeating: "x", count: 256))
        #expect(calls.renamed.isEmpty && model.error != nil)

        await model.confirmRename("ME", displayName: "  Daily Phone  ")
        #expect(calls.renamed.count == 1 && calls.renamed[0].1 == "Daily Phone")
        #expect(model.rows[0].name == "Daily Phone" && model.error == nil)

        calls.renameResult = .forbidden
        await model.confirmRename("OTHER", displayName: "Renamed")
        #expect(model.error == "This device can't be renamed here. Manage it on your account page.")

        calls.renameResult = .failed
        await model.confirmRename("OTHER", displayName: "Renamed")
        #expect(model.error == "That device couldn't be renamed. Check your connection and try again.")
        #expect(model.rows.count == 3)

        let nonOIDC = DevicesSettingsModel(actions: .init(
            load: { calls.rows },
            canSignOut: { true },
            rename: { _, _ in .forbidden }
        ))
        await nonOIDC.load()
        await nonOIDC.confirmRename("OTHER", displayName: "Renamed")
        #expect(nonOIDC.error == "You don't have permission to rename this device.")
    }

    @Test("verify actions follow current and target device trust, keeping OIDC account page intact")
    func verifyMatrix() async {
        let calls = Calls()
        let port = FakeAccountPagePort([.devices: URL(string: "https://account.example/?action=devices")!])
        let model = DevicesSettingsModel(actions: .init(
            load: { calls.rows },
            canSignOut: { false },
            accountPage: AccountPageActions(port: port, show: { _ in }),
            makeVerifyView: { AnyView(EmptyView()) },
            startOtherDeviceVerification: { calls.startedOtherVerification += 1 }
        ))
        await model.load()
        #expect(model.offersAccountPage)
        #expect(!model.canVerify(model.rows[0]), "already verified current device")
        #expect(model.canVerify(model.rows[1]), "unverified other device when current is verified")
        #expect(!model.canVerify(model.rows[2]), "unknown trust device cannot be verified blindly")

        await model.startVerification(for: model.rows[1])
        #expect(calls.startedOtherVerification == 1)

        calls.rows = [
            .init(id: "ME", name: "Halo", lastSeen: nil, isCurrent: true, trust: .unverified),
            .init(id: "OTHER", name: "iPad", lastSeen: nil, isCurrent: false, trust: .unverified),
        ]
        await model.load()
        #expect(model.canVerify(model.rows[0]), "unverified current device can verify itself")
        #expect(!model.canVerify(model.rows[1]), "unverified current device cannot verify another device directly")
        await model.startVerification(for: model.rows[0])
        #expect(calls.startedOtherVerification == 1, "verifying current device opens RecoveryView without starting other-device SAS")

        calls.rows = [
            .init(id: "ME", name: "Halo", lastSeen: nil, isCurrent: true, trust: .unknown),
            .init(id: "OTHER", name: "iPad", lastSeen: nil, isCurrent: false, trust: .unverified),
        ]
        await model.load()
        #expect(!model.canVerify(model.rows[0]))
        #expect(!model.canVerify(model.rows[1]))
    }
}

@MainActor
@Suite("DevicesSettingsModel sign-out (M18-13)")
struct DevicesSignOutTests {
    final class Calls: @unchecked Sendable {  // test double touched from one test at a time
        var signedOut: [[String]] = []
        var result: DevicesSettingsActions.SignOutFailure?
        var rows: [DevicesSettingsActions.Row] = [
            .init(id: "ME", name: "Halo", lastSeen: nil, isCurrent: true),
            .init(id: "A", name: "A", lastSeen: nil, isCurrent: false),
            .init(id: "B", name: "B", lastSeen: nil, isCurrent: false),
        ]
    }

    private func model(_ calls: Calls, canSignOut: Bool = true) -> DevicesSettingsModel {
        DevicesSettingsModel(actions: .init(
            load: { calls.rows }, canSignOut: { canSignOut },
            signOut: { ids, _ in
                calls.signedOut.append(ids)
                if calls.result == nil { calls.rows.removeAll { ids.contains($0.id) } }
                return calls.result
            }))
    }

    @Test("signing out the others removes them and never lists this device among them")
    func signsOutOthers() async {
        let calls = Calls()
        let model = model(calls)
        await model.load()
        #expect(model.canSignOut && model.others.map(\.id) == ["A", "B"])
        await model.confirmSignOut(model.others.map(\.id), password: "pw")
        #expect(calls.signedOut == [["A", "B"]] && model.rows.map(\.id) == ["ME"] && model.error == nil)
    }

    @Test("a wrong password asks again and keeps the sessions; an empty password asks nothing")
    func wrongPassword() async {
        let calls = Calls()
        calls.result = .wrongPassword
        let model = model(calls)
        await model.load()
        await model.confirmSignOut([], password: "pw")
        await model.confirmSignOut(["A"], password: "")
        #expect(calls.signedOut.isEmpty)
        await model.confirmSignOut(["A"], password: "wrong")
        #expect(model.pendingSignOut == ["A"] && model.error != nil && model.rows.count == 3)
    }

    @Test("an account page account (OIDC) offers no sign-out here")
    func oidc() async {
        let calls = Calls()
        let model = model(calls, canSignOut: false)
        await model.load()
        #expect(!model.canSignOut)
    }
}
