import XCTest
@testable import ZiplineKit

final class JSONLeavesTests: XCTestCase {
    func testReadableTitlesAndByteCounts() {
        XCTAssertEqual(JSONLeaves.title(forKey: "latest.data.fileViews"), "File Views")
        XCTAssertEqual(JSONLeaves.title(forKey: "latest.data.urls"), "Links")
        XCTAssertEqual(JSONLeaves.title(forKey: "latest.data.storage"), "Storage Used")
        XCTAssertEqual(JSONLeaves.title(forKey: "storage.available"), "Storage Available")
        XCTAssertEqual(JSONLeaves.title(forKey: "users"), "Users")
        XCTAssertTrue(JSONLeaves.isByteCount(key: "latest.data.storage"))
        XCTAssertTrue(JSONLeaves.isByteCount(key: "storage.total"))
        XCTAssertFalse(JSONLeaves.isByteCount(key: "latest.data.files"))
    }

    // Shape of /api/stats: {latest: {createdAt, data: {…}}, points: [{id, createdAt, files, …}]}
    private let stats: JSONValue = .object([
        "latest": .object([
            "createdAt": .string("2026-11-29T18:20:00.123Z"),
            "data": .object([
                "files": .number(12),
                "users": .number(2),
                "types": .array([.object(["type": .string("image/png"), "sum": .number(9)])]),
            ]),
        ]),
        "points": .array([
            .object(["id": .string("b"), "createdAt": .string("2026-11-29T10:00:00.000Z"), "files": .number(12)]),
            .object(["id": .string("a"), "createdAt": .string("2026-11-28T10:00:00Z"), "files": .number(10)]),
        ]),
    ])

    func testNumbersUsePathsSortedAndSkipArrays() {
        XCTAssertEqual(JSONLeaves.numbers(in: stats).map(\.key), ["latest.data.files", "latest.data.users"])
        XCTAssertEqual(JSONLeaves.numbers(in: stats).map(\.value), [12, 2])
    }

    func testSeriesSortedByDateWithAndWithoutFractionalSeconds() {
        let series = JSONLeaves.series(in: stats)
        XCTAssertEqual(series.map { $0.values["files"] }, [10, 12])
        XCTAssertLessThan(series[0].date, series[1].date)
    }

    func testNoSeriesWithoutDates() {
        XCTAssertEqual(JSONLeaves.series(in: .object(["types": .array([.object(["sum": .number(1)])])])), [])
        XCTAssertEqual(JSONLeaves.series(in: .array([])), [])
        XCTAssertEqual(JSONLeaves.series(in: .number(3)), [])
    }
}
