import XCTest
import ZiplineKit

final class ByteSizeTests: XCTestCase {
    func testByteSizeParse() {
        XCTAssertEqual(ByteSize.parse("25mb"), 26_214_400)
        XCTAssertEqual(ByteSize.parse("95MB"), 99_614_720)
        XCTAssertEqual(ByteSize.parse("1.5gb"), 1_610_612_736)
        XCTAssertEqual(ByteSize.parse("500 kb"), 512_000)
        XCTAssertEqual(ByteSize.parse("1024"), 1024)
        XCTAssertEqual(ByteSize.parse("10b"), 10)
        XCTAssertEqual(ByteSize.parse("200000mb"), 209_715_200_000)
        XCTAssertNil(ByteSize.parse("abc"))
        XCTAssertNil(ByteSize.parse(""))
    }

    func testByteSizeFormat() {
        XCTAssertEqual(ByteSize.format(1_288_490), "1.2 MB")
        XCTAssertEqual(ByteSize.format(999), "999 B")
        XCTAssertEqual(ByteSize.format(26_214_400), "25 MB")
        XCTAssertEqual(ByteSize.format(1_610_612_736), "1.5 GB")
        XCTAssertEqual(ByteSize.format(1_048_575), "1 MB")   // 1023.999 KB is not "1024 KB"
    }
}
