import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing
@testable import HaloPlatform

@Suite("TodayWidgetStore")
struct TodayWidgetStoreTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("halo-today-\(UUID().uuidString)", isDirectory: true)
    private var directory: URL { root.appendingPathComponent("today-widget", isDirectory: true) }
    private let titles = TodayWidgetTitles(revision: "r1", items: [.init(day: "2027-01-02", text: "Milk")])

    private func record(account: String = "a") -> TodayWidgetRecord {
        TodayWidgetRecord(account: account, todoDays: ["2027-01-02"], reminders: [Date(timeIntervalSince1970: 1_798_891_200.25)], wantsTitles: true, titlesRevision: "r1", updatedAt: Date())
    }

    @Test("both parts read back exactly, in a folder that stays out of backups; the titles go alone")
    func roundTrip() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let store = TodayWidgetStore(directory: directory), record = record()
        #expect(store.record() == nil && store.titles() == nil)
        store.save(record)
        #expect(store.save(titles))
        #expect(store.record() == record && store.titles() == titles)
        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        store.removeTitles()
        #expect(store.record() == record && store.titles() == nil)
        store.clear()
        #expect(store.record() == nil && !FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("signing out deletes the widget's copy; signing out of another account leaves it")
    func erased() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let locations = AccountDataLocations(
            stores: root.appendingPathComponent("matrix"), shareInbox: root.appendingPathComponent("inbox"), search: root.appendingPathComponent("search"),
            chatShortcuts: root.appendingPathComponent("shortcuts.json"), todayWidget: directory)
        let ann = try UserID("@ann:x.org"), bob = try UserID("@bob:x.org"), store = TodayWidgetStore(directory: directory)
        store.save(record(account: AccountHash.of(ann)))
        #expect(store.save(titles))
        await AccountDataEraser.erase(locations, account: bob, keeping: [KeptAccount(userID: ann, storeID: "s")], keychain: InMemoryKeychain())
        #expect(store.record() != nil && store.titles() != nil)
        await AccountDataEraser.erase(locations, account: ann, keeping: [KeptAccount(userID: bob, storeID: "s")], keychain: InMemoryKeychain())
        #expect(store.record() == nil && store.titles() == nil)
        store.save(record(account: AccountHash.of(bob)))
        await AccountDataEraser.erase(locations, account: bob, keychain: InMemoryKeychain())
        #expect(AccountDataEraser.leftovers(in: locations).isEmpty)
    }
}
