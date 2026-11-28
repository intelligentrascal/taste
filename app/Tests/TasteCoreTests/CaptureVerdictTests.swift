import Testing
@testable import TasteCore

/// Intent: the agreed plan's honest whole-page capture. A stitched page is complete only when it reached the
/// bottom; a page past the 16,000 px cap or one that stopped early is kept and says how far it got.
@Suite struct CaptureVerdictTests {
    @Test func reachingTheBottomIsComplete() {
        let v = Capturing.verdict(coveredBottom: 5_200, pageHeight: 5_200)
        #expect(v.state == .complete)
        #expect(v.height == 5_200)
    }

    @Test func stoppingEarlyIsIncomplete() {
        let v = Capturing.verdict(coveredBottom: 8_000, pageHeight: 12_400)
        #expect(v.state == .incomplete)
        #expect(v.detail == "Ended at 8,000 of 12,400 px")
    }

    @Test func pagesPastTheCapAreIncomplete() {
        let v = Capturing.verdict(coveredBottom: 21_000, pageHeight: 21_000)
        #expect(v.state == .incomplete)
        #expect(v.height == 16_000)
        #expect(v.detail == "Ended at 16,000 of 21,000 px (Taste keeps up to 16,000 px)")
    }
}
