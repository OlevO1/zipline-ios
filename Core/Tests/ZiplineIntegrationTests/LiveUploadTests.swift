import Foundation
import XCTest
import ZiplineKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Live upload tests against a live server (ZIPLINE_IT_URL), following the live server rules:
/// every upload is named `zl-ios-test-`, has `x-zipline-deletes-at: 1h`, and the test deletes only its own IDs.
/// Skipped without `ZIPLINE_IT_*`. The password may contain `&` and `#`, so `. ~/.config/zipline-it.env` won't do; load it literally:
/// `while IFS= read -r l; do case "$l" in ZIPLINE_IT_*=*) export "$l";; esac; done < ~/.config/zipline-it.env`
final class LiveUploadTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("LiveUploadTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    // MARK: - Tests

    func testLiveSingleUpload() async throws {
        let client = try await liveClient()
        let content = Data((0..<1024).map { _ in UInt8.random(in: 0...255) })
        let id = Self.shortID()
        let src = try source(content, name: "zl-ios-test-\(id).bin", mime: "application/octet-stream")
        let file = try await uploader(client).upload(src, options: options(id)) { _, _ in }
        try await cleanUp(file.id, client) {
            XCTAssertTrue(file.name.hasPrefix("zl-ios-test-"), file.name)
            var request = URLRequest(url: file.url)
            request.setValue(Self.clientInfo.userAgent, forHTTPHeaderField: "User-Agent")
            let (data, response) = try await LiveTransport.session.data(for: request)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
            XCTAssertEqual(data, content)
        }
    }

    func testLiveUnicodeOriginalName() async throws {
        let client = try await liveClient()
        let id = Self.shortID()
        let name = "zl-ios-test-café crème 📸.txt"
        let src = try source(Data("café \(id)".utf8), name: name, mime: "text/plain")
        var opts = options(id)
        opts.keepOriginalName = true
        let file = try await uploader(client).upload(src, options: opts) { _, _ in }
        try await cleanUp(file.id, client) {
            try await waitUntilStored(file.id, client)
            let stored = try await client.send(HTTPRequest(.get, "/api/user/files/\(file.id)"), as: JSONValue.self)
            XCTAssertEqual(stored["originalName"], .string(name))
        }
    }

    func testLiveChunkedUpload() async throws {
        let client = try await liveClient()
        let config = try await client.send(HTTPRequest(.get, "/api/server/public"), as: ServerPublicConfig.self)
        let chunks = ChunkConfig(config)
        guard chunks.enabled else { throw XCTSkip("chunking is disabled on the server") }
        // a sparse file larger than the threshold (default server: 95 MB threshold → 100 MiB, 4 × 25 MiB)
        let size = max(100 * 1_048_576, chunks.threshold + 1)
        let id = Self.shortID()
        let url = dir.appendingPathComponent("zl-ios-test-\(id).bin")
        XCTAssertTrue(FileManager.default.createFile(atPath: url.path, contents: nil))
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(size))
        try handle.close()
        let src = UploadSource(fileURL: url, filename: url.lastPathComponent, mimeType: "application/octet-stream", size: size)

        let last = Locked<Int64>(0)
        let file = try await uploader(client, chunks: chunks).upload(src, options: options(id)) { sent, _ in
            last.set(sent)
        }
        try await cleanUp(file.id, client) {
            XCTAssertTrue(file.pending, "the last response of a chunked upload is pending: true")
            XCTAssertEqual(last.value, size)
            try await waitUntilStored(file.id, client)
            let stored = try await client.send(HTTPRequest(.get, "/api/user/files/\(file.id)"), as: JSONValue.self)
            XCTAssertEqual(stored["size"], .number(Double(size)))
        }
    }

    func testLiveExpiryAndPassword() async throws {
        let client = try await liveClient()
        let id = Self.shortID()
        let src = try source(Data("password \(id)".utf8), name: "zl-ios-test-\(id).txt", mime: "text/plain")
        var opts = options(id)          // expiry is 1h per the live rule (not 1d)
        opts.password = UUID().uuidString
        let file = try await uploader(client).upload(src, options: opts) { _, _ in }
        try await cleanUp(file.id, client) {
            let deletesAt = try XCTUnwrap(file.deletesAt)
            XCTAssertEqual(deletesAt.timeIntervalSinceNow, 3600, accuracy: 120)
            // only the list without search and /recent return the password flag (filePasswordExtra); GET :id and search don't
            let recent = try await client.send(HTTPRequest(.get, "/api/user/recent", query: [URLQueryItem(name: "take", value: "20")]),
                                               as: JSONValue.self)
            guard case .array(let files) = recent, let stored = files.first(where: { $0["id"] == .string(file.id) }) else {
                return XCTFail("not among the recent files")
            }
            XCTAssertEqual(stored["password"], .bool(true))
            XCTAssertNotEqual(stored["deletesAt"], .null)
        }
    }

    func testLiveExpiryOverMaxRejected() async throws {
        let client = try await liveClient()
        let config = try await client.send(HTTPRequest(.get, "/api/server/public"), as: ServerPublicConfig.self)
        guard config.files.maxExpiration != nil else { throw XCTSkip("the test server has no maxExpiration") }
        let id = Self.shortID()
        let src = try source(Data("never \(id)".utf8), name: "zl-ios-test-\(id).txt", mime: "text/plain")
        var opts = options(id)
        opts.expiry = .never
        do {
            let file = try await uploader(client).upload(src, options: opts) { _, _ in }
            try await cleanUp(file.id, client) { XCTFail("the server accepted a .never expiry despite the limit") }
        } catch {
            guard let error = error as? ZiplineError, case .api(_, 1001, _) = error else { return XCTFail("unexpected error:\(error)") }
        }
    }

    // MARK: - Helpers

    private static let clientInfo = ClientInfo(device: "Linux IT", appVersion: "1.0.0")

    private static func shortID() -> String {
        String(UUID().uuidString.prefix(8)).lowercased()
    }

    /// Signs in with the `ZIPLINE_IT_*` data; skips without it. The password never appears anywhere.
    private func liveClient() async throws -> ZiplineClient {
        let env = ProcessInfo.processInfo.environment
        guard let raw = env["ZIPLINE_IT_URL"], let user = env["ZIPLINE_IT_USER"], let pass = env["ZIPLINE_IT_PASS"] else {
            throw XCTSkip("ZIPLINE_IT_URL / _USER / _PASS not set")
        }
        let server = try ServerURL.normalize(raw)
        let transport = LiveTransport()
        let auth = AuthService(server: server, transport: transport, clientInfo: Self.clientInfo)
        guard case .success(let credentials) = try await auth.login(username: user, password: pass, totpCode: nil) else {
            throw XCTSkip("the test account would need TOTP")
        }
        return ZiplineClient(server: server, token: credentials.token, transport: transport, clientInfo: Self.clientInfo)
    }

    private func uploader(_ client: ZiplineClient, chunks: ChunkConfig = .fallback) -> Uploader {
        Uploader(client: client, chunks: chunks, tempDirectory: dir.appendingPathComponent("tmp"))
    }

    /// The live rule: 1 hour expiry, and the name on the server is `zl-ios-test-<id>` (overridden via `x-zipline-filename`).
    private func options(_ id: String) -> UploadOptions {
        var options = UploadOptions()
        options.expiry = .after("1h")
        options.filename = "zl-ios-test-\(id)"
        return options
    }

    private func source(_ data: Data, name: String, mime: String) throws -> UploadSource {
        let url = dir.appendingPathComponent(UUID().uuidString)
        try data.write(to: url)
        return UploadSource(fileURL: url, filename: name, mimeType: mime, size: Int64(data.count))
    }

    /// The server assembles a chunked upload in the background; before deleting we wait until the content is available.
    private func waitUntilStored(_ id: String, _ client: ZiplineClient) async throws {
        for _ in 0..<60 {
            if let response = try? await client.send(HTTPRequest(.get, "/api/user/files/\(id)/raw", headers: ["Range": "bytes=0-0"])),
               response.status == 206 || response.status == 200 {
                return
            }
            try await Task.sleep(for: .seconds(1))
        }
        XCTFail("the uploaded file is still not available after 60 s")
    }

    /// Runs the checks, and afterwards deletes its own upload no matter what.
    private func cleanUp(_ id: String, _ client: ZiplineClient, _ checks: () async throws -> Void) async throws {
        var failure: Error?
        do { try await checks() } catch { failure = error }
        do {
            _ = try await client.send(HTTPRequest(.delete, "/api/user/files/\(id)"))
        } catch {
            XCTFail("could not delete own upload (\(id)): \(error)")
        }
        if let failure { throw failure }
    }
}

/// Thread-safe value for the progress closure.
private final class Locked<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value { lock.withLock { stored } }
    func set(_ value: Value) { lock.withLock { stored = value } }
}

/// URLSession transport for Linux live tests: stores no cookies, streams a `.file` body from the file.
private final class LiveTransport: HTTPTransport {
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.timeoutIntervalForResource = 600
        return URLSession(configuration: configuration)
    }()

    func send(_ request: HTTPRequest, baseURL: URL, progress: ProgressHandler?) async throws(ZiplineError) -> HTTPResponse {
        var urlRequest = request.urlRequest(baseURL: baseURL)
        do {
            let data: Data
            let response: URLResponse
            if case .file(let file, let contentType) = request.body {
                urlRequest.setValue(contentType, forHTTPHeaderField: "Content-Type")
                (data, response) = try await Self.session.upload(for: urlRequest, fromFile: file)
                let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber)?.int64Value ?? 0
                progress?(size, size)
            } else {
                (data, response) = try await Self.session.data(for: urlRequest)
            }
            guard let http = response as? HTTPURLResponse else { throw ZiplineError.network("not an HTTP response") }
            var headers: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let key = key as? String, let value = value as? String { headers[key] = value }
            }
            return HTTPResponse(status: http.statusCode, headers: headers, body: data)
        } catch is CancellationError {
            throw .cancelled
        } catch {
            throw .network(error.localizedDescription)
        }
    }
}
