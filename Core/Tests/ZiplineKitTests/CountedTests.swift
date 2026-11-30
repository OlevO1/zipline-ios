import XCTest
import ZiplineKit

final class CountedTests: XCTestCase {
    func testCounted() {
        XCTAssertEqual(1.counted("file"), "1 file")
        XCTAssertEqual(0.counted("file"), "0 files")
        XCTAssertEqual(3.counted("entry", "entries"), "3 entries")
    }
}
