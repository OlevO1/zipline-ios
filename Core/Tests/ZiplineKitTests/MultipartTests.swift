import XCTest
import ZiplineKit

final class MultipartTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("MultipartTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func source(_ content: Data, name: String, mime: String = "text/plain") throws -> UploadSource {
        let url = dir.appendingPathComponent(UUID().uuidString)
        try content.write(to: url)
        return UploadSource(fileURL: url, filename: name, mimeType: mime, size: Int64(content.count))
    }

    private func body(_ source: UploadSource, range: ClosedRange<Int64>? = nil, boundary: String = "B") throws -> (Data, Int64) {
        let out = dir.appendingPathComponent("body-\(UUID().uuidString)")
        let length = try Multipart.writeBody(source: source, range: range, boundary: boundary, to: out)
        return (try Data(contentsOf: out), length)
    }

    private func dispositionLine(_ data: Data) -> String {
        String(decoding: data, as: UTF8.self).components(separatedBy: "\r\n")[1]
    }

    func testSingleBodyBytes() throws {
        let (data, length) = try body(source(Data("hello".utf8), name: "a.txt"))
        let expected = "--B\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.txt\"; filename*=UTF-8''a.txt\r\nContent-Type: text/plain\r\n\r\nhello\r\n--B--\r\n"
        XCTAssertEqual(String(decoding: data, as: UTF8.self), expected)
        XCTAssertEqual(length, Int64(data.count))   // the returned length == size of the written body
    }

    /// A deleted or shorter source is a local file error (.file), not a decoding error of the server response; no half body is left.
    func testUnreadableSourceIsFileError() throws {
        let missing = UploadSource(fileURL: dir.appendingPathComponent("missing"), filename: "a.txt", mimeType: "text/plain", size: 5)
        let out = dir.appendingPathComponent("body-missing")
        XCTAssertThrowsError(try Multipart.writeBody(source: missing, range: nil, boundary: "B", to: out)) {
            XCTAssertEqual($0 as? ZiplineError, .file("Couldn't read the file to upload: a.txt"))
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: out.path))
    }

    func testUnicodeFilenameMultipart() throws {
        let (data, _) = try body(source(Data("x".utf8), name: "crème brûlée façade.jpg", mime: "image/jpeg"))
        XCTAssertEqual(dispositionLine(data),
            "Content-Disposition: form-data; name=\"file\"; filename=\"cr_me br_l_e fa_ade.jpg\"; filename*=UTF-8''cr%C3%A8me%20br%C3%BBl%C3%A9e%20fa%C3%A7ade.jpg")
    }

    func testQuoteInFilename() throws {
        let (data, _) = try body(source(Data("x".utf8), name: "résumé \"quoted\".pdf", mime: "application/pdf"))
        XCTAssertEqual(dispositionLine(data),
            "Content-Disposition: form-data; name=\"file\"; filename=\"r_sum_ _quoted_.pdf\"; filename*=UTF-8''r%C3%A9sum%C3%A9%20%22quoted%22.pdf")
    }

    func testControlCharactersCannotBreakHeaders() throws {
        let (data, _) = try body(source(Data("x".utf8), name: "a\r\nX-Evil: 1\\.txt"))
        XCTAssertEqual(dispositionLine(data),
            "Content-Disposition: form-data; name=\"file\"; filename=\"a__X-Evil: 1_.txt\"; filename*=UTF-8''a%0D%0AX-Evil%3A%201%5C.txt")
    }

    func testRFC5987Delimiters() throws {
        let (data, _) = try body(source(Data("x".utf8), name: "don't (1)*.png", mime: "image/png"))
        XCTAssertEqual(dispositionLine(data),
            "Content-Disposition: form-data; name=\"file\"; filename=\"don't (1)*.png\"; filename*=UTF-8''don%27t%20%281%29%2A.png")
    }

    func testRangeBody() throws {
        let src = try source(Data("0123456789".utf8), name: "r.bin", mime: "application/octet-stream")
        let (data, length) = try body(src, range: 3...5)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.hasSuffix("\r\n\r\n345\r\n--B--\r\n"), text)
        XCTAssertEqual(length, Int64(data.count))
    }

    func testRangeBeyondFileThrows() throws {
        let src = try source(Data("0123".utf8), name: "r.bin")
        XCTAssertThrowsError(try body(src, range: 2...9))
    }

    func testZeroByteFile() throws {
        let (data, length) = try body(source(Data(), name: "empty.txt"))
        XCTAssertTrue(String(decoding: data, as: UTF8.self).hasSuffix("Content-Type: text/plain\r\n\r\n\r\n--B--\r\n"))
        XCTAssertEqual(length, Int64(data.count))
    }

    func testLargeFileStreams() throws {
        let url = dir.appendingPathComponent("sparse.bin")
        XCTAssertTrue(FileManager.default.createFile(atPath: url.path, contents: nil))
        let size: Int64 = 50 * 1024 * 1024
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(size))
        try handle.close()
        let src = UploadSource(fileURL: url, filename: "big.bin", mimeType: "application/octet-stream", size: size)
        let out = dir.appendingPathComponent("big-body")
        let length = try Multipart.writeBody(source: src, range: nil, boundary: "B", to: out)
        let framing = Int64(try body(source(Data(), name: "big.bin", mime: "application/octet-stream")).0.count)
        XCTAssertEqual(length, size + framing)
        let onDisk = try FileManager.default.attributesOfItem(atPath: out.path)[.size] as? NSNumber
        XCTAssertEqual(onDisk?.int64Value, size + framing)
    }

    func testContentType() {
        XCTAssertEqual(Multipart.contentType(boundary: "B"), "multipart/form-data; boundary=B")
    }
}
