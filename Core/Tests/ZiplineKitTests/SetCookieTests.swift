import Foundation
import XCTest
import ZiplineKit

final class SetCookieTests: XCTestCase {
    private let url = URL(string: "https://zip.example.com")!

    private func value(_ header: String?, named name: String = "zipline_session") -> String? {
        let headers = header.map { ["set-cookie": $0] } ?? [:]
        return SetCookie.value(named: name, in: HTTPResponse(status: 200, headers: headers), url: url)
    }

    func testSetCookieParsing() {
        XCTAssertEqual(value("a=1; Path=/\nzipline_session=xyz; HttpOnly"), "xyz")
        XCTAssertEqual(value("a=1; Path=/\nzipline_session=xyz; HttpOnly", named: "a"), "1")
        XCTAssertNil(value("a=1; Path=/"))
        XCTAssertNil(value(nil))
    }

    func testAttributesAreNotCookies() {
        XCTAssertNil(value("a=1; Path=/", named: "Path"))
        XCTAssertNil(value("a=1; zipline_session=attr"))
    }

    func testValueKeepsEqualsSigns() {
        XCTAssertEqual(value("zipline_session=Fe26.2*1*abc==; Max-Age=1209600"), "Fe26.2*1*abc==")
    }

    /// Darwin joins multiple Set-Cookie values into one header with commas, and Expires contains a comma too.
    func testCommaJoinedHeader() {
        XCTAssertEqual(value("a=1; Expires=Wed, 09 Jun 2027 10:18:14 GMT; Path=/, zipline_session=xyz; HttpOnly"), "xyz")
    }

    /// A deleted cookie (empty value) is not a cookie; if the name appears more than once, the last value counts.
    func testEmptyAndRepeatedValues() {
        XCTAssertNil(value("zipline_session=; Max-Age=0"))
        XCTAssertEqual(value("zipline_session=; Max-Age=0\nzipline_session=new; Path=/"), "new")
    }
}
