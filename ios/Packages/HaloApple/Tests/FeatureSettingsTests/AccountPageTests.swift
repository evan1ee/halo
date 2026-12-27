import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@testable import FeatureSettings

@MainActor
@Suite("Account page")
struct AccountPageTests {
    @MainActor
    final class Browser {
        var shown: [URL] = []
        /// Runs while the page is on screen.
        var whileOpen: () async -> Void = {}
        func show(_ url: URL) async {
            shown.append(url)
            await whileOpen()
        }
    }

    final class Devices: @unchecked Sendable {  // test double touched from one test at a time
        var rows: [DevicesSettingsActions.Row]? = [
            .init(id: "ME", name: "Halo", lastSeen: nil, isCurrent: true),
            .init(id: "OLD", name: "Old phone", lastSeen: nil, isCurrent: false),
        ]
    }

    private let list = URL(string: "https://account.example.org/?action=org.matrix.devices_list")!
    private let old = URL(string: "https://account.example.org/?action=org.matrix.device_view&device_id=OLD")!

    private func devices(_ store: Devices, _ port: FakeAccountPagePort, _ browser: Browser, canSignOut: Bool = false) -> DevicesSettingsModel {
        DevicesSettingsModel(actions: .init(
            load: { store.rows }, canSignOut: { canSignOut },
            accountPage: AccountPageActions(port: port, show: { await browser.show($0) })))
    }

    @Test("without an address, or when it can't be asked for, nothing is offered")
    func hidden() async {
        let port = FakeAccountPagePort()
        let model = AccountPageModel(page: .profile, actions: .init(port: port, show: { _ in }))
        await model.load()
        #expect(!model.isAvailable)
        port.setAddress(list, of: .profile)
        await model.load()
        #expect(model.isAvailable)
        port.fail(with: .network(retryable: true))
        await model.load()
        #expect(!model.isAvailable)
    }

    @Test("the device list opens its page and is read again once the person comes back")
    func refreshes() async {
        let store = Devices(), browser = Browser(), port = FakeAccountPagePort([.devices: list])
        let model = devices(store, port, browser)
        await model.load()
        #expect(model.offersAccountPage && model.rows.count == 2)
        browser.whileOpen = {
            #expect(model.accountPage?.isOpen == true)
            await model.openAccountPage()  // a second tap opens nothing
            store.rows?.removeLast()
        }
        await model.openAccountPage()
        #expect(browser.shown == [list])
        #expect(model.rows.map(\.id) == ["ME"] && model.accountPage?.isOpen == false)
    }

    @Test("a device opens its own page")
    func oneDevice() async {
        let browser = Browser(), port = FakeAccountPagePort([.devices: list, .device("OLD"): old])
        let model = devices(Devices(), port, browser)
        await model.load()
        await model.openAccountPage(device: "OLD")
        #expect(browser.shown == [old])
    }

    @Test("a page that can't be opened says so and keeps the list")
    func failure() async {
        let browser = Browser(), port = FakeAccountPagePort([.devices: list])
        let model = devices(Devices(), port, browser)
        await model.load()
        port.fail(with: .network(retryable: true))
        await model.openAccountPage()
        #expect(browser.shown.isEmpty && model.accountPage?.failed == true && model.rows.count == 2)
        #expect(model.offersAccountPage, "the button stays, to try again")
    }

    @Test("a password account signs devices out in Halo and isn't sent to a website")
    func passwordAccount() async {
        let model = devices(Devices(), FakeAccountPagePort([.devices: list]), Browser(), canSignOut: true)
        await model.load()
        #expect(model.canSignOut && !model.offersAccountPage)
    }
}
