import Foundation
import XCTest
import ZiplineKit

final class UploadSummaryTests: XCTestCase {
    private let uploaded: UploadedFile = {
        let json = #"{"id":"1","name":"a.png","mimeType":"image/png","url":"https://zip.example.com/u/a.png","pending":false}"#
        return try! JSONDecoder().decode(UploadedFile.self, from: Data(json.utf8))
    }()

    func testMixedStatesAreWeightedByBytes() {
        let summary = UploadSummary(states: [
            (.done(uploaded), 100),
            (.uploading(sent: 50, total: 200), 200),
            (.waiting, 100),
        ])
        XCTAssertEqual(summary.total, 3)
        XCTAssertEqual(summary.finished, 1)
        XCTAssertEqual(summary.failed, 0)
        XCTAssertEqual(summary.percent, 37)                    // (100 + 50 + 0) / 400
        XCTAssertEqual(summary.title, "1/3 uploaded · 37%")
    }

    func testUploadProgressIsScaledToTheFileSize() {
        // The multipart body is larger than the file: the ratio counts, not the raw byte count.
        let summary = UploadSummary(states: [(.uploading(sent: 600, total: 1200), 1000)])
        XCTAssertEqual(summary.percent, 50)
    }

    func testAllDoneIsOneHundredPercent() {
        let summary = UploadSummary(states: [(.done(uploaded), 10), (.done(uploaded), 0)])
        XCTAssertEqual(summary.percent, 100)
        XCTAssertEqual(summary.title, "2/2 uploaded · 100%")
    }

    func testFailedCountsAndCancelledIsLeftOut() {
        let summary = UploadSummary(states: [
            (.done(uploaded), 100),
            (.failed(.network("offline")), 100),
            (.cancelled, 5000),
        ])
        XCTAssertEqual(summary.total, 2)                       // the cancelled one doesn't count
        XCTAssertEqual(summary.finished, 1)
        XCTAssertEqual(summary.failed, 1)
        XCTAssertEqual(summary.percent, 50)
        // the bar shows the failure too, otherwise "1/2 uploaded · 50%" would look stuck
        XCTAssertEqual(summary.title, "1/2 uploaded · 1 failed")
    }

    func testEmptyAndZeroByteQueuesDoNotDivideByZero() {
        XCTAssertEqual(UploadSummary(states: []).percent, 0)
        XCTAssertEqual(UploadSummary(states: [(.waiting, 0)]).percent, 0)
        XCTAssertEqual(UploadSummary(states: [(.uploading(sent: 0, total: 0), 10)]).percent, 0)
    }
}
