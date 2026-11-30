import XCTest
import ZiplineKit

final class ExpiryTests: XCTestCase {
    func testExpiryChoicesNoLimit() {
        XCTAssertEqual(Expiry.choices(maxExpiration: nil),
                       [.serverDefault, .after("1h"), .after("1d"), .after("7d"), .after("30d"), .after("90d"), .after("365d"), .never])
    }

    func testExpiryChoicesRespectMaxExpiration() {
        XCTAssertEqual(Expiry.choices(maxExpiration: "30d"),
                       [.serverDefault, .after("1h"), .after("1d"), .after("7d"), .after("30d")])
    }

    func testChoicesContainOddMax() {
        // clamped() returns the limit, so it must be among the selectable items.
        XCTAssertEqual(Expiry.choices(maxExpiration: "2w"),
                       [.serverDefault, .after("1h"), .after("1d"), .after("7d"), .after("2w")])
    }

    func testDefaultClampedToMax() {
        XCTAssertEqual(Expiry.never.clamped(maxExpiration: "30d"), .after("30d"))
        XCTAssertEqual(Expiry.after("365d").clamped(maxExpiration: "30d"), .after("30d"))
        XCTAssertEqual(Expiry.after("1d").clamped(maxExpiration: "30d"), .after("1d"))
        XCTAssertEqual(Expiry.at(Date().addingTimeInterval(60 * 86_400)).clamped(maxExpiration: "30d"), .after("30d"))
        let soon = Expiry.at(Date().addingTimeInterval(86_400))
        XCTAssertEqual(soon.clamped(maxExpiration: "30d"), soon)
        XCTAssertEqual(Expiry.serverDefault.clamped(maxExpiration: "30d"), .serverDefault)
        for e in [Expiry.serverDefault, .never, .after("365d"), .at(Date().addingTimeInterval(3600))] {
            XCTAssertEqual(e.clamped(maxExpiration: nil), e)
        }
    }

    func testExpiryHeaderValue() {
        XCTAssertNil(Expiry.serverDefault.headerValue)
        XCTAssertEqual(Expiry.never.headerValue, "never")
        XCTAssertEqual(Expiry.after("7d").headerValue, "7d")
        let date = try! Date("2026-12-01T00:00:00Z", strategy: .iso8601)
        XCTAssertEqual(Expiry.at(date).headerValue, "date=2026-12-01T00:00:00.000Z")
    }

    func testTitles() {
        XCTAssertEqual(Expiry.serverDefault.title, "Server Default")
        XCTAssertEqual(Expiry.never.title, "Never")
        XCTAssertEqual(Expiry.after("1h").title, "1 hour")
        XCTAssertEqual(Expiry.after("7d").title, "1 week")
        XCTAssertEqual(Expiry.after("30d").title, "30 days")
        XCTAssertEqual(Expiry.after("365d").title, "1 year")
        XCTAssertEqual(Expiry.after("2w").title, "2 weeks")
    }

    /// An old saved "Custom Date" default: the server would reject a past date with 1001.
    func testPastDateClampsToServerDefault() {
        let past = Expiry.at(Date().addingTimeInterval(-60))
        XCTAssertEqual(past.clamped(maxExpiration: nil), .serverDefault)
        XCTAssertEqual(past.clamped(maxExpiration: "30d"), .serverDefault)
        let future = Expiry.at(Date().addingTimeInterval(3600))
        XCTAssertEqual(future.clamped(maxExpiration: nil), future)
    }
}
