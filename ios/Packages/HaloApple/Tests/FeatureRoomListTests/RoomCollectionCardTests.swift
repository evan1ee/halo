#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import FeatureRoomList

@MainActor
@Suite("Services cards")
struct RoomCollectionCardTests {
    @Test("a card with a one-line text is as tall as one with two lines")
    func equalHeights() throws {
        let collection = try #require(RoomCollection.allCases.first)
        func height(_ notice: String) -> CGFloat {
            let card = RoomCollectionCard(collection: collection, notice: notice) {}
            return UIHostingController(rootView: card).sizeThatFits(in: CGSize(width: 240, height: CGFloat.greatestFiniteMagnitude)).height
        }
        #expect(height("Short") == height("A text that is long enough to need a second line in the card"))
    }
}
#endif
