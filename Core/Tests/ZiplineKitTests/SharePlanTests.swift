import Foundation
import XCTest
import ZiplineKit

final class SharePlanTests: XCTestCase {
    private func source(_ name: String, size: Int64) -> UploadSource {
        UploadSource(fileURL: URL(fileURLWithPath: "/tmp/\(name)"), filename: name, mimeType: "image/jpeg", size: size)
    }

    func testFilesOverTheServerLimitAreLeftOut() {
        let plan = SharePlan(
            files: [source("small.jpg", size: 100), source("exact.jpg", size: 1000), source("big.mov", size: 1001)],
            linkCount: 0, textCount: 0, maxFileSize: 1000
        )
        XCTAssertEqual(plan.uploadable.map(\.filename), ["small.jpg", "exact.jpg"])   // the limit itself still fits
        XCTAssertEqual(plan.oversized.map(\.filename), ["big.mov"])
        XCTAssertEqual(plan.uploadableBytes, 1100)
        XCTAssertTrue(plan.canProceed)
    }

    func testWithoutAKnownLimitEverythingIsAccepted() {
        let plan = SharePlan(files: [source("huge.mov", size: 5_000_000_000)], linkCount: 0, textCount: 0, maxFileSize: nil)
        XCTAssertEqual(plan.uploadable.count, 1)
        XCTAssertTrue(plan.oversized.isEmpty)
    }

    func testFilesAskAboutUploading() {
        let plan = SharePlan(files: [source("a.jpg", size: 1)], linkCount: 0, textCount: 0, maxFileSize: nil)
        XCTAssertEqual(plan.title, "Upload to Zipline?")
        XCTAssertEqual(plan.actionTitle, "Upload")
        XCTAssertFalse(plan.shortensLinks)
    }

    func testALinkAloneAsksAboutShorteningByDefault() {
        var plan = SharePlan(files: [], linkCount: 1, textCount: 0, maxFileSize: nil)
        XCTAssertEqual(plan.linkMode, .shorten)
        XCTAssertEqual(plan.title, "Shorten the link with Zipline?")
        XCTAssertEqual(plan.actionTitle, "Shorten")
        XCTAssertTrue(plan.shortensLinks)
        XCTAssertTrue(plan.canProceed)

        plan.linkMode = .uploadAsText
        XCTAssertEqual(plan.title, "Upload to Zipline?")
        XCTAssertEqual(plan.actionTitle, "Upload")
        XCTAssertFalse(plan.shortensLinks)
    }

    func testALinkTogetherWithFilesOrTextIsAnUpload() {
        // The link would still be shortened, but the question and button are about uploading.
        let withFile = SharePlan(files: [source("a.jpg", size: 1)], linkCount: 1, textCount: 0, maxFileSize: nil)
        XCTAssertEqual(withFile.actionTitle, "Upload")
        XCTAssertTrue(withFile.shortensLinks)
        let withText = SharePlan(files: [], linkCount: 1, textCount: 1, maxFileSize: nil)
        XCTAssertEqual(withText.title, "Upload to Zipline?")
    }

    func testNothingToDoWhenEveryFileIsTooLarge() {
        let plan = SharePlan(files: [source("big.mov", size: 10)], linkCount: 0, textCount: 0, maxFileSize: 5)
        XCTAssertFalse(plan.canProceed)
        XCTAssertFalse(SharePlan(files: [], linkCount: 0, textCount: 0, maxFileSize: nil).canProceed)
        XCTAssertTrue(SharePlan(files: [], linkCount: 0, textCount: 1, maxFileSize: nil).canProceed)
    }

    func testLinkModeTitles() {
        XCTAssertEqual(SharePlan.LinkMode.allCases.map(\.title), ["Shorten", "Upload as Text"])
    }
}
