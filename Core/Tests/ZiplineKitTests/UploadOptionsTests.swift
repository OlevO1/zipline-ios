import XCTest
import ZiplineKit

final class UploadOptionsTests: XCTestCase {
    func testDefaultOptionsNoHeaders() {
        XCTAssertEqual(UploadOptions().headers(), [:])
    }

    func testAllOptionsHeaders() {
        var o = UploadOptions(); o.format = .randomWords; o.expiry = .after("7d"); o.password = "pw"; o.maxViews = 5; o.folderID = "F"
        o.keepOriginalName = true; o.compression = .init(type: "webp", percent: 80); o.domain = "img.example.com"
        o.filename = "café.png"; o.extensionless = true; o.compatibleImages = false; o.copyLinkWhenDone = false
        XCTAssertEqual(o.headers(), ["x-zipline-format": "random-words", "x-zipline-deletes-at": "7d", "x-zipline-password": "pw",
            "x-zipline-max-views": "5", "x-zipline-folder": "F", "x-zipline-original-name": "true",
            "x-zipline-image-compression-type": "webp", "x-zipline-image-compression-percent": "80",
            "x-zipline-domain": "img.example.com", "x-zipline-filename": "caf%C3%A9.png", "x-zipline-extensionless": "true"])
    }

    func testEmptyStringsSendNoHeader() {
        var o = UploadOptions(); o.password = ""; o.folderID = ""; o.domain = ""; o.filename = ""
        XCTAssertEqual(o.headers(), [:])
    }

    func testFilenameHeaderKeepsURIComponentUnreserved() {
        var o = UploadOptions(); o.filename = "a-b_c.d!e~f*g'h(i)j k/l"
        XCTAssertEqual(o.headers()["x-zipline-filename"], "a-b_c.d!e~f*g'h(i)j%20k%2Fl")
    }

    func testOptionsCodableRoundTrip() throws {
        var o = UploadOptions(); o.format = .gfycat; o.expiry = .at(Date(timeIntervalSince1970: 1_800_000_000.5)); o.password = "pw"
        o.maxViews = 3; o.folderID = "F"; o.keepOriginalName = true; o.compression = .init(type: "jpg", percent: 40)
        o.domain = "d.example"; o.filename = "x.png"; o.extensionless = true; o.compatibleImages = false; o.copyLinkWhenDone = false
        let data = try JSONEncoder().encode(o)
        XCTAssertEqual(try JSONDecoder().decode(UploadOptions.self, from: data), o)
        for e in [Expiry.serverDefault, .never, .after("7d")] {
            var p = UploadOptions(); p.expiry = e
            XCTAssertEqual(try JSONDecoder().decode(UploadOptions.self, from: JSONEncoder().encode(p)), p)
        }
    }

    func testFormatTitles() {
        XCTAssertEqual(FileNameFormat.allCases.map(\.title), ["Random", "UUID", "Date", "Original Name", "Gfycat", "Random Words"])
    }

    func testTextFilename() {
        XCTAssertEqual(UploadSource.textFilename(for: "Hello / world: this is a very long text that gets cut off"),
                       "Hello world this is a very lon.txt")
        XCTAssertEqual(UploadSource.textFilename(for: ""), "text.txt")
        XCTAssertEqual(UploadSource.textFilename(for: " \n\t?*| "), "text.txt")
        XCTAssertEqual(UploadSource.textFilename(for: "first line\nsecond"), "first line second.txt")
    }

    /// The password is sent in a header that Node reads as latin1: only printable ASCII would match later.
    func testPasswordMustBeASCII() {
        XCTAssertTrue(UploadOptions.isValidPassword(nil))
        XCTAssertTrue(UploadOptions.isValidPassword(""))
        XCTAssertTrue(UploadOptions.isValidPassword("Abc 123!~"))
        XCTAssertFalse(UploadOptions.isValidPassword("pässword"))
        XCTAssertFalse(UploadOptions.isValidPassword("a\tb"))
    }
}
