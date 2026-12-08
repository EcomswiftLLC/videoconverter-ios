import XCTest
@testable import Fluxa

final class ReviewPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func snapshot(
        exports: Int = 3, sessions: Int = 3, installedDaysAgo: Double = 1,
        adSecondsAgo: Double? = nil, lastRequestDaysAgo: Double? = nil, lastVersion: String? = nil,
        adOnScreen: Bool = false, sheetOnScreen: Bool = false
    ) -> ReviewSnapshot {
        ReviewSnapshot(
            installDate: now.addingTimeInterval(-installedDaysAgo * 86_400),
            sessionCount: sessions,
            successfulExports: exports,
            lastAdDismissed: adSecondsAgo.map { now.addingTimeInterval(-$0) },
            lastRequestDate: lastRequestDaysAgo.map { now.addingTimeInterval(-$0 * 86_400) },
            lastRequestVersion: lastVersion,
            currentVersion: "1.0",
            adOnScreen: adOnScreen,
            shareSheetOnScreen: sheetOnScreen
        )
    }

    private func decide(_ s: ReviewSnapshot, succeeded: Bool = true) -> ReviewDecision {
        ReviewPolicy.evaluate(s, exportSucceeded: succeeded, now: now)
    }

    func testRequestsAfterThirdSuccessfulExport() {
        XCTAssertEqual(decide(snapshot()), .request)
    }

    func testNeverAfterAnErrorOrCancel() {
        XCTAssertEqual(decide(snapshot(), succeeded: false), .blocked(.exportNotSuccessful))
    }

    func testNeedsThreeExports() {
        XCTAssertEqual(decide(snapshot(exports: 2)), .blocked(.tooFewExports))
        XCTAssertEqual(decide(snapshot(exports: 9)), .request)
    }

    func testNeedsTwoDaysOrThreeSessions() {
        XCTAssertEqual(decide(snapshot(sessions: 2, installedDaysAgo: 1.9)), .blocked(.tooSoonAfterInstall))
        XCTAssertEqual(decide(snapshot(sessions: 2, installedDaysAgo: 2.1)), .request)
        XCTAssertEqual(decide(snapshot(sessions: 3, installedDaysAgo: 0.1)), .request)
    }

    func testNotWithinSixtySecondsOfAnAd() {
        if case .blocked(.adShownRecently(let left)) = decide(snapshot(adSecondsAgo: 20)) {
            XCTAssertEqual(left, 40, accuracy: 0.01)
        } else {
            XCTFail("expected an ad block")
        }
        XCTAssertEqual(decide(snapshot(adSecondsAgo: 61)), .request)
    }

    func testNeverWhileAnAdOrSheetIsOnScreen() {
        XCTAssertEqual(decide(snapshot(adOnScreen: true)), .blocked(.adOnScreen))
        XCTAssertEqual(decide(snapshot(sheetOnScreen: true)), .blocked(.shareSheetOnScreen))
    }

    func testOncePerVersionAndEvery120Days() {
        XCTAssertEqual(decide(snapshot(lastRequestDaysAgo: 300, lastVersion: "1.0")), .blocked(.alreadyAskedThisVersion))
        XCTAssertEqual(decide(snapshot(lastRequestDaysAgo: 119, lastVersion: "0.9")), .blocked(.askedRecently))
        XCTAssertEqual(decide(snapshot(lastRequestDaysAgo: 121, lastVersion: "0.9")), .request)
    }

    func testTrackerCountsAndStoresTheCounters() {
        let suite = "fx.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let tracker = ReviewTracker(defaults: defaults)
        tracker.recordSessionStart()
        tracker.recordSessionStart()
        tracker.recordExportSuccess()
        tracker.recordAdDismissed(at: now)
        tracker.recordRequested(version: "1.0", at: now)
        let s = tracker.snapshot(adOnScreen: false, shareSheetOnScreen: false, version: "1.0")
        XCTAssertEqual(s.sessionCount, 2)
        XCTAssertEqual(s.successfulExports, 1)
        XCTAssertEqual(s.lastAdDismissed, now)
        XCTAssertEqual(s.lastRequestVersion, "1.0")
    }

    func testRateRowOpensTheWriteReviewPage() {
        XCTAssertEqual(AppLinks.writeReview.absoluteString, "https://apps.apple.com/app/id6836751803?action=write-review")
    }

    func testAdDisclosureSaysAnAdMayShowOnlyWhenAvailable() {
        XCTAssertEqual(AdDisclosure.export, "Saving or sharing may ask you to watch a short ad first, when one is available.")
    }

    func testEveryFormatIsOffered() {
        XCTAssertEqual(FormatCategory.allCases.flatMap { OutputFormat.formats(in: $0) }.count, OutputFormat.allCases.count)
        XCTAssertTrue(OutputFormat.formats(in: .video).contains(.ogv))
        XCTAssertTrue(OutputFormat.mkv.videoCodecs.contains(.theora))
    }
}
