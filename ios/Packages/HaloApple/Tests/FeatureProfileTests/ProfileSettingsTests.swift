import Foundation
import Testing
@testable import FeatureProfile

@MainActor
@Suite("ProfileSettingsModel")
struct ProfileSettingsTests {
    private final class Log: @unchecked Sendable { var saved: [String] = []; var unignored: [String] = []; var fail = false }

    private func model(_ log: Log, name: String? = "Ann", ignored: [String]? = ["@bob:x.org"]) -> ProfileSettingsModel {
        ProfileSettingsModel(actions: ProfileSettingsActions(
            loadName: { name }, saveName: { log.saved.append($0); return !log.fail },
            loadIgnored: { ignored }, unignore: { log.unignored.append($0); return !log.fail }))
    }

    @Test("loads the name and the ignored list; saving needs a changed, non-empty name")
    func save() async {
        let log = Log()
        let m = model(log)
        await m.load()
        #expect(m.name == "Ann" && m.ignored == ["@bob:x.org"] && !m.canSave)
        m.name = "  "
        #expect(!m.canSave)
        m.name = " Anna "
        #expect(m.canSave)
        await m.save()
        #expect(log.saved == ["Anna"] && !m.canSave && m.message == "Saved.")
    }

    @Test("a failed save or unignore is reported and keeps the state; unignoring removes the entry")
    func failures() async {
        let log = Log()
        let m = model(log)
        await m.load()
        m.name = "Zed"
        log.fail = true
        await m.save()
        #expect(m.canSave && m.message?.contains("couldn't be saved") == true)
        await m.unignore("@bob:x.org")
        #expect(m.ignored == ["@bob:x.org"])
        log.fail = false
        await m.unignore("@bob:x.org")
        #expect(m.ignored.isEmpty)
    }

    @Test("the status shows what the server holds, and changes only once the server has it")
    func status() async {
        let log = Log()
        var actions = ProfileSettingsActions(loadName: { "Ann" }, saveName: { _ in true }, loadIgnored: { [] }, unignore: { _ in true })
        actions.status = ProfileStatusActions(load: { .status("😴", until: nil) }, save: { _, _ in !log.fail })
        let m = ProfileSettingsModel(actions: actions)
        await m.load()
        #expect(m.offersStatus && m.status == "😴")
        log.fail = true
        await m.setStatus("☕")
        #expect(m.status == "😴" && m.message != nil)
        log.fail = false
        await m.setStatus(nil)
        #expect(m.status == nil && m.message == nil)
    }

    @Test("no status is offered when the server can't keep one")
    func statusUnsupported() async {
        var actions = ProfileSettingsActions(loadName: { "Ann" }, saveName: { _ in true }, loadIgnored: { [] }, unignore: { _ in true })
        actions.status = ProfileStatusActions(load: { .unsupported }, save: { _, _ in true })
        let m = ProfileSettingsModel(actions: actions)
        await m.load()
        #expect(!m.offersStatus && m.isLoaded)
    }

    @Test("an ended status isn't shown, and a chosen duration gives the end that is saved")
    func statusEnds() async {
        var actions = ProfileSettingsActions(loadName: { "Ann" }, saveName: { _ in true }, loadIgnored: { [] }, unignore: { _ in true })
        actions.status = ProfileStatusActions(load: { .status("😴", until: Date(timeIntervalSince1970: 50)) }, save: { _, _ in true })
        let m = ProfileSettingsModel(actions: actions, now: { Date(timeIntervalSince1970: 100) })
        await m.load()
        #expect(m.status == nil && m.statusEnd == nil)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        await m.setStatus("☕", for: .hour, calendar: utc)
        #expect(m.statusEnd == Date(timeIntervalSince1970: 3700))
        await m.setStatus("☕", for: .today, calendar: utc)
        #expect(m.statusEnd == Date(timeIntervalSince1970: 86_400))
        await m.setStatus(nil)
        #expect(m.status == nil && m.statusEnd == nil)
    }

    private final class Box: @unchecked Sendable { var model: ProfileSettingsModel? }

    @Test("what the device last saw shows at once, and the server's answer of no photo removes it")
    func cached() async {
        var actions = ProfileSettingsActions(loadName: { "Anna" }, saveName: { _ in true }, loadIgnored: { [] }, unignore: { _ in true })
        actions.cached = CachedProfile(name: "Ann", avatar: Data([1]), status: .status("😴", until: nil))
        actions.status = ProfileStatusActions(load: { .status("☕", until: nil) }, save: { _, _ in true })
        let m = ProfileSettingsModel(actions: actions)
        #expect(m.name == "Ann" && m.avatar == Data([1]) && m.status == "😴" && m.offersStatus && !m.canSave)
        await m.load()
        #expect(m.name == "Anna" && m.avatar == nil && m.status == "☕")
    }

    @Test("what the user changes while the profile loads is not put back")
    func changedWhileLoading() async {
        let box = Box()
        var actions = ProfileSettingsActions(
            loadName: {
                await box.model?.setStatus("☕")
                await box.model?.removePhoto()
                await MainActor.run { box.model?.name = "Typed" }
                return "Ann"
            },
            saveName: { _ in true }, loadIgnored: { [] }, unignore: { _ in true },
            loadAvatar: { Data([1]) }, removeAvatar: { true })
        actions.cached = CachedProfile(name: "Ann", avatar: Data([1]), status: .status("😴", until: nil))
        actions.status = ProfileStatusActions(load: { .status("😴", until: nil) }, save: { _, _ in true })
        let m = ProfileSettingsModel(actions: actions)
        box.model = m
        await m.load()
        #expect(m.status == "☕" && m.avatar == nil && m.name == "Typed" && m.canSave)
    }

    @Test("a profile that can't be loaded leaves the screen unloaded")
    func loadFails() async {
        let m = model(Log(), name: nil)
        await m.load()
        #expect(!m.isLoaded && m.message != nil)
    }

    @Test("choosing a photo uploads it and shows it; removing clears it; a refused photo is reported")
    func avatar() async {
        final class Box: @unchecked Sendable { var data: Data?; var accept = true }
        let box = Box()
        let m = ProfileSettingsModel(actions: ProfileSettingsActions(
            loadName: { "Ann" }, saveName: { _ in true }, loadIgnored: { [] }, unignore: { _ in true },
            loadAvatar: { box.data }, setAvatar: { if box.accept { box.data = $0 }; return box.accept }, removeAvatar: { box.data = nil; return true }))
        await m.load()
        #expect(m.avatar == nil)
        await m.choosePhoto(Data([9]))
        #expect(m.avatar == Data([9]) && m.message == "Photo updated.")
        await m.removePhoto()
        #expect(m.avatar == nil)
        box.accept = false
        await m.choosePhoto(Data([1]))
        #expect(m.avatar == nil && m.message?.contains("couldn't be used") == true)

        // If the server hasn't synced the new avatar URL yet, keep the uploaded bytes visible.
        let delayed = ProfileSettingsModel(actions: ProfileSettingsActions(
            loadName: { "Ann" }, saveName: { _ in true }, loadIgnored: { [] }, unignore: { _ in true },
            loadAvatar: { nil }, setAvatar: { _ in true }, removeAvatar: { true }))
        await delayed.load()
        await delayed.choosePhoto(Data([5, 6]))
        #expect(delayed.avatar == Data([5, 6]) && delayed.message == "Photo updated.")
    }
}
