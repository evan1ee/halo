import Foundation
import HaloDomain
import HaloFoundation
import HaloTestSupport
import Testing

@testable import FeatureSettings

@MainActor
@Suite("NotificationKeywordsViewModel")
struct NotificationKeywordsTests {
    @Test("Loading shows the keywords the server has")
    func loads() async {
        let model = NotificationKeywordsViewModel(port: FakeNotificationKeywordsPort(keywords: ["halo", "deploy"]))
        #expect(model.phase == .loading)
        await model.load()
        #expect(model.phase == .loaded)
        #expect(model.keywords == ["halo", "deploy"])
    }

    @Test("A failed first load says why and a retry recovers")
    func loadFails() async {
        let port = FakeNotificationKeywordsPort(keywords: ["halo"])
        port.fail(with: .network(retryable: true))
        let model = NotificationKeywordsViewModel(port: port)
        await model.load()
        #expect(model.phase == .failed(HaloErrorCopy.message(for: .network(retryable: true))))
        port.fail(with: nil)
        await model.load()
        #expect(model.phase == .loaded)
        #expect(model.keywords == ["halo"])
    }

    @Test("Adding trims the text, clears the field and lists the keyword")
    func adds() async {
        let port = FakeNotificationKeywordsPort()
        let model = NotificationKeywordsViewModel(port: port)
        await model.load()
        model.draft = "  Launch  "
        await model.add()
        #expect(model.keywords == ["Launch"])
        #expect(model.draft.isEmpty)
        #expect(model.error == nil)
        #expect((try? await port.keywords()) == ["Launch"])
    }

    @Test("Refused keywords explain why and change nothing", arguments: [
        ("   ", NotificationKeywordPolicy.Problem.empty),
        (String(repeating: "a", count: 65), .tooLong),
        ("gro*", .wildcard),
        ("what?", .wildcard),
        ("HALO", .duplicate),
    ])
    func refuses(_ typed: String, _ problem: NotificationKeywordPolicy.Problem) async {
        let port = FakeNotificationKeywordsPort(keywords: ["halo"])
        let model = NotificationKeywordsViewModel(port: port)
        await model.load()
        model.draft = typed
        await model.add()
        #expect(model.error == NotificationKeywordsViewModel.message(for: problem))
        #expect(model.keywords == ["halo"])
        #expect(model.draft == typed)
    }

    @Test("The list is capped")
    func capped() async {
        let existing = (0..<NotificationKeywordPolicy.maximumCount).map { "word\($0)" }
        let model = NotificationKeywordsViewModel(port: FakeNotificationKeywordsPort(keywords: existing))
        await model.load()
        model.draft = "one more"
        await model.add()
        #expect(model.error == NotificationKeywordsViewModel.message(for: .tooMany))
        #expect(model.keywords.count == NotificationKeywordPolicy.maximumCount)
    }

    @Test("A failed add keeps the typed text and shows the error; a retry works and clears it")
    func addFails() async {
        let port = FakeNotificationKeywordsPort()
        let model = NotificationKeywordsViewModel(port: port)
        await model.load()
        model.draft = "halo"
        port.fail(with: .network(retryable: true))
        await model.add()
        #expect(model.error == HaloErrorCopy.message(for: .network(retryable: true)))
        #expect(model.draft == "halo")
        #expect(model.keywords.isEmpty)
        port.fail(with: nil)
        await model.add()
        #expect(model.error == nil)
        #expect(model.keywords == ["halo"])
    }

    @Test("Removing takes the keyword out; a failure keeps it and says so")
    func removes() async {
        let port = FakeNotificationKeywordsPort(keywords: ["halo", "deploy"])
        let model = NotificationKeywordsViewModel(port: port)
        await model.load()
        port.fail(with: .forbidden)
        await model.remove("halo")
        #expect(model.keywords == ["halo", "deploy"])
        #expect(model.error == HaloErrorCopy.message(for: .forbidden))
        port.fail(with: nil)
        await model.remove("halo")
        #expect(model.keywords == ["deploy"])
        #expect(model.error == nil)
    }

    @Test("The Add button needs text")
    func canAdd() async {
        let model = NotificationKeywordsViewModel(port: FakeNotificationKeywordsPort())
        #expect(!model.canAdd)
        model.draft = " x "
        #expect(model.canAdd)
        model.draft = "   "
        #expect(!model.canAdd)
    }
}
