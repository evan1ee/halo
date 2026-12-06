import Foundation
import HaloDomain
import HaloFoundation
import MatrixRustSDK
import Testing
@testable import HaloMatrixAdapter

@Suite("HaloBadge adapter")
struct HaloBadgeExtractorTests {
    @Test func canonicalContentKeepsOnlyStrictJSON() {
        let strict = #"{"type":"one.mbm.halo.badge.award","content":{"v":1,"award_id":"award_one"}}"#
        #expect(HaloBadgeEventExtractor.canonicalContent(ofEvent: strict)["award_id"]?.string == "award_one")
        // A fraction can't be canonical: the content becomes empty, so its hash never matches an anchor.
        let loose = #"{"type":"one.mbm.halo.badge.award","content":{"v":1.5}}"#
        #expect(HaloBadgeEventExtractor.canonicalContent(ofEvent: loose) == .object([:]))
        #expect(HaloBadgeEventExtractor.canonicalContent(ofEvent: "not json") == .object([:]))
    }

    @Test func filterLetsEveryBadgeTimelineTypeThrough() {
        #expect(Set(HaloBadgeEventExtractor.eventTypes) == Set(HaloBadgeEventType.allCases.map(\.rawValue)))
    }

    @Test func writeErrorsWithoutAServerAnswerAreRetryable() {
        #expect(MatrixHaloBadgeTransport.mapWrite(ClientError.Generic(msg: "connection lost", details: nil)) == .network(retryable: true))
        #expect(MatrixHaloBadgeTransport.mapWrite(HaloError.forbidden) == .forbidden)
    }
}
