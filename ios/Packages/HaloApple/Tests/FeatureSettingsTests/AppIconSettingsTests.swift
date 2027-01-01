import Foundation
import Testing
@testable import FeatureSettings

/// iOS as the picker sees it: it remembers one icon name and may refuse a change.
@MainActor
private final class FakeIconSystem {
    var supported = true
    var name: String?
    var refuses = false
    private(set) var requests: [String?] = []

    var actions: AppIconActions {
        AppIconActions(
            isSupported: { self.supported },
            currentName: { self.name },
            setName: { name in
                self.requests.append(name)
                if self.refuses { return false }
                self.name = name
                return true
            }
        )
    }
}

@MainActor
@Suite("App icon picker")
struct AppIconSettingsTests {
    @Test("Previewing changes nothing until the icon is used")
    func previewThenApply() async {
        let system = FakeIconSystem()
        let model = AppIconViewModel(actions: system.actions)
        #expect(model.current == .halo)
        #expect(!model.canApply)

        model.select(.ripple)
        #expect(system.requests.isEmpty)
        #expect(model.current == .halo)
        #expect(model.canApply)

        await model.apply()
        #expect(system.requests == ["AppIcon-Ripple"])
        #expect(model.current == .ripple)
        #expect(model.outcome == .changed)
        #expect(!model.canApply)
    }

    @Test("The choice iOS kept is shown at the next launch, and Halo restores the primary icon")
    func restoreAndReturnToDefault() async {
        let system = FakeIconSystem()
        system.name = "AppIcon-Tide"
        let model = AppIconViewModel(actions: system.actions)
        #expect(model.current == .tide)
        #expect(model.preview == .tide)

        model.select(.halo)
        await model.apply()
        #expect(system.requests == [nil])
        #expect(system.name == nil)
        #expect(model.current == .halo)
    }

    @Test("A refused change keeps the old icon, says so, and can be retried")
    func refusal() async {
        let system = FakeIconSystem()
        system.refuses = true
        let model = AppIconViewModel(actions: system.actions)
        model.select(.dusk)

        await model.apply()
        #expect(model.current == .halo)
        #expect(model.outcome == .failed)
        #expect(model.canApply)

        system.refuses = false
        await model.apply()
        #expect(model.current == .dusk)
        #expect(model.outcome == .changed)
    }

    @Test("A device without alternate icons is never asked to change")
    func unsupported() async {
        let system = FakeIconSystem()
        system.supported = false
        let model = AppIconViewModel(actions: system.actions)
        model.select(.sunrise)

        #expect(!model.canApply)
        await model.apply()
        #expect(system.requests.isEmpty)
    }

    @Test("An icon this build no longer has leaves nothing marked, and the primary one can be restored")
    func unknownName() async {
        let system = FakeIconSystem()
        system.name = "AppIcon-Retired"
        let model = AppIconViewModel(actions: system.actions)
        #expect(model.current == nil)
        #expect(model.canApply)

        await model.apply()
        #expect(system.requests == [nil])
        #expect(model.current == .halo)
    }

    @Test("Every offered icon has its artwork and is packaged by the app target")
    func packaging() throws {
        let ios = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../../../..").standardized
        let assets = ios.appendingPathComponent("App/Resources/Assets.xcassets")
        let spec = try String(contentsOf: ios.appendingPathComponent("project.yml"), encoding: .utf8)
        let line = try #require(spec.split(separator: "\n").first { $0.contains("ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES:") })
        let packaged = line.split(separator: ":")[1].split(separator: " ").map(String.init)

        #expect(packaged.sorted() == AppIconChoice.allCases.compactMap(\.alternateName).sorted())
        for choice in AppIconChoice.allCases {
            let preview = assets.appendingPathComponent("\(choice.previewAsset).imageset")
            let images = try #require(try json(preview.appendingPathComponent("Contents.json"))["images"] as? [[String: Any]])
            let pictures = images.compactMap { $0["filename"] as? String }
            #expect(!pictures.isEmpty, "\(choice)")
            for file in pictures {
                #expect(FileManager.default.fileExists(atPath: preview.appendingPathComponent(file).path), "\(choice)/\(file)")
            }

            let icon = ios.appendingPathComponent("App/Resources/\(choice.alternateName ?? "AppIcon").icon")
            let groups = try #require(try json(icon.appendingPathComponent("icon.json"))["groups"] as? [[String: Any]])
            let layers = groups.flatMap { $0["layers"] as? [[String: Any]] ?? [] }.compactMap { $0["image-name"] as? String }
            #expect(!layers.isEmpty, "\(choice)")
            for file in layers {
                #expect(FileManager.default.fileExists(atPath: icon.appendingPathComponent("Assets/\(file)").path), "\(choice)/\(file)")
            }
        }
    }

    private func json(_ url: URL) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }
}
