import Testing
@testable import FeatureTimeline

@MainActor
@Suite("Pinned place")
struct PinnedPlaceModelTests {
    private let park = PinnedPlaceModel.Coordinate(latitude: 1, longitude: 2)
    private let pier = PinnedPlaceModel.Coordinate(latitude: 3, longitude: 4)

    @Test("there is no place to send until the person moves the map; then it is named")
    func needsAMove() async {
        let model = PinnedPlaceModel { _ in "River Park" }
        model.mapRested(at: park, byUser: false)
        #expect(model.coordinate == nil && model.name == nil)
        model.mapRested(at: park, byUser: true)
        #expect(model.coordinate == park && model.name == nil)
        await model.settled()
        #expect(model.name == "River Park")
    }

    @Test("the button never carries the last place's name for a new one")
    func nameFollowsPlace() async {
        let park = park
        let model = PinnedPlaceModel { $0 == park ? "River Park" : nil }
        model.mapRested(at: park, byUser: true)
        await model.settled()
        model.mapRested(at: pier, byUser: true)
        #expect(model.name == nil)
        await model.settled()
        #expect(model.coordinate == pier && model.name == nil)
    }
}
