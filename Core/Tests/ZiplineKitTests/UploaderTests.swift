import Foundation
import Synchronization
import XCTest
import ZiplineKit

/// Thread-safe storage for `@Sendable` test closures.
final class Locked<Value: Sendable>: Sendable {
    private let mutex: Mutex<Value>
    init(_ value: Value) { mutex = Mutex(value) }
    var value: Value { mutex.withLock { $0 } }
    @discardableResult func update<R: Sendable>(_ body: @Sendable (inout Value) -> R) -> R { mutex.withLock { body(&$0) } }
}

/// Async transport: also calls progress, and can wait (cancellation test).
final class ScriptedTransport: HTTPTransport {
    let handler: @Sendable (HTTPRequest, ProgressHandler?) async throws(ZiplineError) -> HTTPResponse
    init(_ handler: @escaping @Sendable (HTTPRequest, ProgressHandler?) async throws(ZiplineError) -> HTTPResponse) { self.handler = handler }
    func send(_ request: HTTPRequest, baseURL: URL, progress: ProgressHandler?) async throws(ZiplineError) -> HTTPResponse {
        try await handler(request, progress)
    }
}

final class UploaderTests: XCTestCase {
    private var dir: URL!
    private var temp: URL!
    private let sleeps = Locked<[Duration]>([])
    private let small = ChunkConfig(enabled: true, threshold: 20, chunkSize: 10, maxFileSize: nil)

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("UploaderTests-\(UUID().uuidString)")
        temp = dir.appendingPathComponent("tmp")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    // MARK: - Helpers

    private func source(size: Int, name: String = "a.png", mime: String = "image/png") throws -> UploadSource {
        let url = dir.appendingPathComponent(UUID().uuidString)
        try Data((0..<size).map { UInt8($0 % 251) }).write(to: url)
        return UploadSource(fileURL: url, filename: name, mimeType: mime, size: Int64(size))
    }

    private func uploader(_ transport: any HTTPTransport, chunks: ChunkConfig? = nil) -> Uploader {
        let client = ZiplineClient(server: URL(string: "https://h")!, token: "T", transport: transport,
                                   clientInfo: ClientInfo(device: "iPhone", appVersion: "1.0.0"))
        let sleeps = sleeps
        return Uploader(client: client, chunks: chunks ?? small,
                        retry: RetryPolicy(sleep: { d in sleeps.update { $0.append(d) } }), tempDirectory: temp)
    }

    private func tempIsEmpty() -> Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: temp.path)) ?? []).isEmpty
    }

    private static func partialOK(_ token: String) -> HTTPResponse {
        FixtureTransport.json(200, #"{"files":[],"partialSuccess":true,"partialToken":"\#(token)"}"#)
    }
    private static let finalOK = FixtureTransport.json(200,
        #"{"deletesAt":"2026-11-29T19:20:00.123Z","files":[{"id":"9","name":"x.mp4","type":"video/mp4","url":"https://h/i/x.mp4","pending":true}],"partialSuccess":true}"#)

    /// A 3-chunk (25 bytes, chunk size 10) chain: `override` can replace the response to request n (from 0).
    private func chain(_ override: @escaping @Sendable (_ index: Int, _ request: HTTPRequest) throws(ZiplineError) -> HTTPResponse? = { _, _ in nil }) -> FixtureTransport {
        let count = Locked(0)
        return FixtureTransport { (request: HTTPRequest) throws(ZiplineError) -> HTTPResponse in
            let index = count.update { n in defer { n += 1 }; return n }
            if let response = try override(index, request) { return response }
            switch request.headers["content-range"] {
            case "bytes 0-9/25": return Self.partialOK("t1")
            case "bytes 10-19/25": return Self.partialOK("t2")
            default: return Self.finalOK
            }
        }
    }

    private func expectError(_ matches: (ZiplineError) -> Bool, _ body: () async throws(ZiplineError) -> UploadedFile,
                             file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await body()
            XCTFail("did not throw", file: file, line: line)
        } catch {
            XCTAssertTrue(matches(error), "unexpected error:\(error)", file: file, line: line)
        }
    }

    private static func api(_ status: Int, _ code: Int?) -> (ZiplineError) -> Bool {
        { if case .api(status, code, _) = $0 { true } else { false } }
    }

    // MARK: - Single request

    func testSingleUpload() async throws {
        let src = try source(size: 5)
        let seenBody = Locked("")
        let transport = FixtureTransport { request in
            if case .file(let url, _) = request.body { seenBody.update { $0 = (try? String(contentsOf: url, encoding: .isoLatin1)) ?? "" } }
            return FixtureTransport.json(200, #"{"files":[{"id":"1","name":"a.png","type":"image/png","url":"https://h/u/a.png"}]}"#)
        }
        var options = UploadOptions(); options.format = .uuid; options.expiry = .after("1h")
        let file = try await uploader(transport).upload(src, options: options) { _, _ in }
        XCTAssertEqual(file, UploadedFile(id: "1", name: "a.png", mimeType: "image/png", url: URL(string: "https://h/u/a.png")!, deletesAt: nil, pending: false))

        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(request.method, .post)
        XCTAssertEqual(request.path, "/api/upload")
        XCTAssertEqual(request.timeout, 120)
        XCTAssertEqual(request.headers["x-zipline-format"], "uuid")
        XCTAssertEqual(request.headers["x-zipline-deletes-at"], "1h")
        XCTAssertNil(request.headers["content-range"])
        guard case .file(_, let contentType) = request.body else { return XCTFail("not a file body") }
        XCTAssertTrue(contentType.hasPrefix("multipart/form-data; boundary=zipline-"), contentType)
        XCTAssertTrue(seenBody.value.contains("filename=\"a.png\""))
        XCTAssertTrue(tempIsEmpty())
    }

    func testRelativeURLMadeAbsolute() async throws {
        let transport = FixtureTransport { _ in
            FixtureTransport.json(200, #"{"files":[{"id":"1","name":"a.png","type":"image/png","url":"/u/a.png"}]}"#)
        }
        let file = try await uploader(transport).upload(try source(size: 3), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(file.url, URL(string: "https://h/u/a.png")!)
    }

    func testFileTooLargeRejected() async throws {
        let transport = FixtureTransport { _ in FixtureTransport.json(200, "{}") }
        let up = uploader(transport, chunks: .init(enabled: true, threshold: 20, chunkSize: 10, maxFileSize: 10))
        let src = try source(size: 11)
        await expectError({ $0 == .fileTooLarge(limit: 10) }) { () throws(ZiplineError) in try await up.upload(src, options: UploadOptions()) { _, _ in } }
        XCTAssertEqual(transport.requests.count, 0)
    }

    func testAsciiOriginalNameUsesSingle() async throws {
        let transport = FixtureTransport { _ in
            FixtureTransport.json(200, #"{"files":[{"id":"1","name":"a.txt","type":"text/plain","url":"/u/a.txt"}]}"#)
        }
        var options = UploadOptions(); options.keepOriginalName = true
        _ = try await uploader(transport, chunks: .fallback).upload(try source(size: 5, name: "a.txt", mime: "text/plain"), options: options) { _, _ in }
        XCTAssertEqual(transport.requests.map(\.path), ["/api/upload"])
    }

    func testUnicodeOriginalNameUsesPartial() async throws {
        let transport = FixtureTransport { _ in Self.finalOK }
        var options = UploadOptions(); options.keepOriginalName = true
        _ = try await uploader(transport, chunks: .fallback).upload(try source(size: 5, name: "café.txt", mime: "text/plain"), options: options) { _, _ in }
        XCTAssertEqual(transport.requests.count, 1)
        let request = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(request.path, "/api/upload/partial")
        XCTAssertEqual(request.headers["content-range"], "bytes 0-4/5")
        XCTAssertEqual(request.headers["x-zipline-p-lastchunk"], "true")
        XCTAssertEqual(request.headers["x-zipline-p-filename"], "caf%C3%A9.txt")
        XCTAssertEqual(request.headers["x-zipline-original-name"], "true")
        XCTAssertNil(request.headers["x-zipline-p-token"])
    }

    /// With chunking disabled the partial endpoint would throw ("Chunks are not enabled"): it goes in one piece.
    func testUnicodeOriginalNameWithChunksDisabledUsesSingle() async throws {
        let transport = FixtureTransport { _ in
            FixtureTransport.json(200, #"{"files":[{"id":"1","name":"a.txt","type":"text/plain","url":"/u/a.txt"}]}"#)
        }
        var options = UploadOptions(); options.keepOriginalName = true
        let disabled = ChunkConfig(enabled: false, threshold: 20, chunkSize: 10, maxFileSize: nil)
        _ = try await uploader(transport, chunks: disabled).upload(try source(size: 5, name: "café.txt", mime: "text/plain"), options: options) { _, _ in }
        XCTAssertEqual(transport.requests.map(\.path), ["/api/upload"])
    }

    /// Late server config: the existing uploader continues with the new chunking.
    func testConfigureChangesChunking() async throws {
        let transport = chain()
        let up = uploader(transport, chunks: ChunkConfig(enabled: false, threshold: 20, chunkSize: 10, maxFileSize: nil))
        let client = ZiplineClient(server: URL(string: "https://h")!, token: "T2", transport: transport,
                                   clientInfo: ClientInfo(device: "iPhone", appVersion: "1.0.0"))
        await up.configure(client: client, chunks: small)
        _ = try await up.upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(transport.requests.map(\.path), Array(repeating: "/api/upload/partial", count: 3))
        XCTAssertEqual(transport.requests.first?.headers["Authorization"], "T2")
    }

    // MARK: - Chunked

    func testChunkedHappyPath() async throws {
        let transport = chain()
        var options = UploadOptions(); options.expiry = .after("1h"); options.folderID = "F"
        let file = try await uploader(transport).upload(try source(size: 25, name: "x.mp4", mime: "video/mp4"), options: options) { _, _ in }

        let requests = transport.requests
        XCTAssertEqual(requests.map(\.path), Array(repeating: "/api/upload/partial", count: 3))
        XCTAssertEqual(requests.map { $0.headers["content-range"] }, ["bytes 0-9/25", "bytes 10-19/25", "bytes 20-24/25"])
        XCTAssertEqual(requests.map { $0.headers["x-zipline-p-lastchunk"] }, ["false", "false", "true"])
        XCTAssertEqual(requests.map { $0.headers["x-zipline-p-token"] }, [nil, "t1", "t2"])
        XCTAssertEqual(requests.map { $0.headers["x-zipline-p-content-length"] }, ["25", "25", "25"])
        XCTAssertEqual(requests.map { $0.headers["x-zipline-p-content-type"] }, ["video/mp4", "video/mp4", "video/mp4"])
        XCTAssertEqual(requests.map { $0.headers["x-zipline-deletes-at"] }, ["1h", "1h", "1h"])
        XCTAssertEqual(requests.map { $0.headers["x-zipline-folder"] }, ["F", "F", "F"])
        XCTAssertEqual(requests.map(\.timeout), [120, 120, 120])
        XCTAssertEqual(file.id, "9")
        XCTAssertEqual(file.url, URL(string: "https://h/i/x.mp4")!)
        XCTAssertEqual(file.deletesAt, try Date("2026-11-29T19:20:00.123Z", strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
        XCTAssertTrue(tempIsEmpty())
    }

    func testPartialFilenameHeaderEncoded() async throws {
        let transport = chain()
        _ = try await uploader(transport).upload(try source(size: 25, name: "café 1.mp4", mime: "video/mp4"), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(transport.requests.first?.headers["x-zipline-p-filename"], "caf%C3%A9%201.mp4")
        XCTAssertEqual(transport.requests.first?.headers["x-zipline-p-content-type"], "video/mp4")
    }

    func testPendingFlag() async throws {
        let file = try await uploader(chain()).upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertTrue(file.pending)
    }

    func testContinuesOnPartialToken() async throws {
        // a non-final response has "files" too: partialToken indicates continuation
        let transport = chain()
        _ = try await uploader(transport).upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(transport.requests.count, 3)
    }

    func testChunkRetrySucceeds() async throws {
        let transport = chain { index, _ throws(ZiplineError) in
            if index == 1 { throw .network("interrupted") }
            return nil
        }
        let file = try await uploader(transport).upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(file.id, "9")
        XCTAssertEqual(transport.requests.map { $0.headers["x-zipline-p-token"] }, [nil, "t1", "t1", "t2"])
        XCTAssertEqual(sleeps.value, [.seconds(1)])
    }

    func testChunkRetriesThenFails() async throws {
        let transport = chain { _, request throws(ZiplineError) in
            if request.headers["content-range"] == "bytes 10-19/25" { throw .network("interrupted") }
            return nil
        }
        let up = uploader(transport)
        let src = try source(size: 25)
        await expectError({ $0 == .network("interrupted") }) { () throws(ZiplineError) in try await up.upload(src, options: UploadOptions()) { _, _ in } }
        XCTAssertEqual(transport.requests.count, 5)
        XCTAssertEqual(sleeps.value, [.seconds(1), .seconds(2), .seconds(4)])
        XCTAssertTrue(tempIsEmpty())
    }

    func testServerErrorRetried() async throws {
        let transport = chain { index, _ in
            index == 1 ? FixtureTransport.json(502, "<html>Bad Gateway</html>") : nil
        }
        _ = try await uploader(transport).upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(sleeps.value, [.seconds(1)])
    }

    func testRateLimitRetried() async throws {
        let transport = chain { index, _ in
            index == 0 ? FixtureTransport.json(429, #"{"error":"Rate limit exceeded","statusCode":429}"#) : nil
        }
        let file = try await uploader(transport).upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(file.id, "9")
        XCTAssertEqual(transport.requests.count, 4)
        XCTAssertEqual(sleeps.value, [.seconds(1)])
    }

    func testClientErrorNotRetried() async throws {
        let transport = chain { _, _ in
            FixtureTransport.json(400, #"{"error":"Quota exceeded","code":5002,"statusCode":400}"#)
        }
        let up = uploader(transport)
        let src = try source(size: 25)
        await expectError(Self.api(400, 5002)) { () throws(ZiplineError) in
            try await up.upload(src, options: UploadOptions()) { _, _ in }
        }
        XCTAssertEqual(transport.requests.count, 1)
        XCTAssertEqual(sleeps.value, [])
        XCTAssertTrue(tempIsEmpty())
    }

    func testInvalidPartialTokenRestarts() async throws {
        let invalid = FixtureTransport.json(400, #"{"error":"Partial upload token is invalid","code":1003,"statusCode":400}"#)
        let once = chain { index, _ in index == 1 ? invalid : nil }
        let file = try await uploader(once).upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(file.id, "9")
        XCTAssertEqual(once.requests.map { $0.headers["content-range"] },
                       ["bytes 0-9/25", "bytes 10-19/25", "bytes 0-9/25", "bytes 10-19/25", "bytes 20-24/25"])
        XCTAssertEqual(once.requests.map { $0.headers["x-zipline-p-token"] }, [nil, "t1", nil, "t1", "t2"])
        XCTAssertEqual(sleeps.value, [.seconds(1)])
    }

    /// The server drops the parts after every interrupted chunk: two failures in a row must not fail either.
    func testInvalidPartialTokenRestartsUpToMaxRetries() async throws {
        let invalid = FixtureTransport.json(400, #"{"error":"Partial upload token is invalid","code":1003,"statusCode":400}"#)
        let twice = chain { index, _ in index == 1 || index == 3 ? invalid : nil }
        let file = try await uploader(twice).upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertEqual(file.id, "9")
        XCTAssertEqual(twice.requests.count, 7)
        XCTAssertEqual(sleeps.value, [.seconds(1), .seconds(2)])

        sleeps.update { $0 = [] }
        let always = chain { _, request in request.headers["content-range"] == "bytes 10-19/25" ? invalid : nil }
        let up = uploader(always)
        let src = try source(size: 25)
        await expectError(Self.api(400, 1003)) { () throws(ZiplineError) in
            try await up.upload(src, options: UploadOptions()) { _, _ in }
        }
        XCTAssertEqual(always.requests.count, 8, "the first chain + 3 restarts, 2 requests each")
        XCTAssertEqual(sleeps.value, [.seconds(1), .seconds(2), .seconds(4)])
        XCTAssertTrue(tempIsEmpty())
    }

    func testProgressMonotonic() async throws {
        let failed = Locked(false)
        let transport = ScriptedTransport { request, progress throws(ZiplineError) in
            guard case .file(let url, _) = request.body else { throw .decoding("no body") }
            let length = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0
            progress?(length / 2, length)
            progress?(length, length)
            if request.headers["content-range"] == "bytes 10-19/25", !failed.update({ f in defer { f = true }; return f }) {
                throw .network("interrupted")   // chunk 2 fails once, after it has already reported 100%
            }
            switch request.headers["content-range"] {
            case "bytes 0-9/25": return Self.partialOK("t1")
            case "bytes 10-19/25": return Self.partialOK("t2")
            default: return Self.finalOK
            }
        }
        let reports = Locked<[[Int64]]>([])
        _ = try await uploader(transport).upload(try source(size: 25), options: UploadOptions()) { sent, total in
            reports.update { $0.append([sent, total]) }
        }
        let values = reports.value
        XCTAssertFalse(values.isEmpty)
        XCTAssertEqual(values.map { $0[0] }, values.map { $0[0] }.sorted(), "\(values)")
        XCTAssertTrue(values.allSatisfy { $0[1] == 25 && $0[0] <= 25 })
        XCTAssertEqual(values.last, [25, 25])
        XCTAssertTrue(values.contains { $0[0] > 0 && $0[0] < 10 }, "progress within a chunk is visible too:\(values)")
    }

    func testCancellation() async throws {
        let (started, signal) = AsyncStream<Void>.makeStream()
        let transport = ScriptedTransport { request, _ throws(ZiplineError) in
            if request.headers["content-range"] == "bytes 10-19/25" {
                signal.yield()
                do { try await Task.sleep(for: .seconds(30)) } catch { throw .cancelled }
            }
            return request.headers["content-range"] == "bytes 0-9/25" ? Self.partialOK("t1") : Self.finalOK
        }
        let up = uploader(transport)
        let src = try source(size: 25)
        // a typed-throws Task closure crashes IRGen in Swift 6.4.3, so plain throws
        let task = Task { try await up.upload(src, options: UploadOptions()) { _, _ in } }
        for await _ in started { break }
        task.cancel()
        let result = await task.result
        XCTAssertEqual(result.error as? ZiplineError, .cancelled)
        XCTAssertTrue(tempIsEmpty())
        XCTAssertEqual(sleeps.value, [])
    }

    func testTempFilesCleanedUp() async throws {
        _ = try await uploader(chain()).upload(try source(size: 25), options: UploadOptions()) { _, _ in }
        XCTAssertTrue(tempIsEmpty())
        let failing = FixtureTransport { _ in FixtureTransport.json(500, "{}") }
        let up = uploader(failing)
        let src = try source(size: 5)
        await expectError(Self.api(500, nil)) { () throws(ZiplineError) in
            try await up.upload(src, options: UploadOptions()) { _, _ in }
        }
        XCTAssertTrue(tempIsEmpty())
    }
}

private extension Result {
    var error: Failure? { if case .failure(let e) = self { e } else { nil } }
}
