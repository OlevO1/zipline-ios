import XCTest
import ZiplineKit

final class MSDurationTests: XCTestCase {
    func testMSDuration() {
        XCTAssertEqual(MSDuration.parse("30d"), 2_592_000)
        XCTAssertEqual(MSDuration.parse("1h"), 3600)
        XCTAssertEqual(MSDuration.parse("2w"), 1_209_600)
        XCTAssertEqual(MSDuration.parse("1y"), 31_557_600)
        XCTAssertEqual(MSDuration.parse("90m"), 5400)
        XCTAssertEqual(MSDuration.parse("1500ms"), 1.5)
        XCTAssertEqual(MSDuration.parse("1.5H"), 5400)
        XCTAssertNil(MSDuration.parse("bad"))
        XCTAssertNil(MSDuration.parse(""))
    }
}
