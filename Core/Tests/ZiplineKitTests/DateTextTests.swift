import Foundation
import XCTest
import ZiplineKit

final class DateTextTests: XCTestCase {
    private let cal: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "hu_HU")
        calendar.timeZone = TimeZone(identifier: "Europe/Budapest")!
        return calendar
    }()

    private var now: Date { at("2026-11-29 15:00") }

    private func at(_ text: String) -> Date {
        let parts = text.split(whereSeparator: { "- :".contains($0) }).map { Int($0)! }
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4])
        return cal.date(from: components)!
    }

    func testRelative() {
        XCTAssertEqual(DateText.relative(at("2026-11-29 14:20"), now: now, calendar: cal), "Today 14:20")
        XCTAssertEqual(DateText.relative(at("2026-11-28 09:05"), now: now, calendar: cal), "Yesterday 09:05")
        XCTAssertEqual(DateText.relative(at("2026-11-26 10:00"), now: now, calendar: cal), "3 days ago")
        XCTAssertEqual(DateText.relative(at("2026-11-20 10:00"), now: now, calendar: cal), "Nov 20, 2026")
        XCTAssertEqual(DateText.relative(at("2026-11-29 15:30"), now: now, calendar: cal), "Today 15:30")   // works for the future (expiry) too
    }

    func testDayBoundariesFollowTheCalendarNotElapsedHours() {
        // 23:50 → 00:10 the next day is only 20 minutes, but already "Yesterday".
        let justAfterMidnight = at("2026-11-30 00:10")
        XCTAssertEqual(DateText.relative(at("2026-11-29 23:50"), now: justAfterMidnight, calendar: cal), "Yesterday 23:50")
        XCTAssertEqual(DateText.relative(at("2026-11-23 10:00"), now: now, calendar: cal), "6 days ago")
        XCTAssertEqual(DateText.relative(at("2026-11-22 10:00"), now: now, calendar: cal), "Nov 22, 2026")
    }

    func testFuture() {
        XCTAssertEqual(DateText.relative(at("2026-11-30 08:00"), now: now, calendar: cal), "Tomorrow 08:00")
        XCTAssertEqual(DateText.relative(at("2026-12-02 08:00"), now: now, calendar: cal), "in 3 days")
        XCTAssertEqual(DateText.relative(at("2027-01-05 08:00"), now: now, calendar: cal), "Jan 5, 2027")
    }
}
