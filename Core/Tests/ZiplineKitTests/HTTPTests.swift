import Foundation
import Synchronization
import XCTest
import ZiplineKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class HTTPTests: XCTestCase {
    private let server = URL(string: "https://h")!
    private let info = ClientInfo(device: "iPhone", appVersion: "1.2.3")

    private func makeClient(
        token: String? = "TOK",
        onUnauthorized: @escaping @Sendable () -> Void = {},
        _ handler: @escaping @Sendable (HTTPRequest) throws(ZiplineError) -> HTTPResponse
    ) -> (ZiplineClient, FixtureTransport) {
        let transport = FixtureTransport(handler)
        let client = ZiplineClient(server: server, token: token, transport: transport, clientInfo: info, onUnauthorized: onUnauthorized)
        return (client, transport)
    }

    func testSendDecodes2xx() async throws {
        let (client, _) = makeClient { _ in FixtureTransport.json(200, #"{"id":"a","username":"u","role":"USER","extra":1}"#) }
        let user: User = try await client.send(HTTPRequest(.get, "/api/user"))
        XCTAssertEqual(user, User(id: "a", username: "u", role: .user))
    }

    func testApiErrorDecoded() async {
        let (client, _) = makeClient { _ in FixtureTransport.json(401, #"{"error":"Invalid token","code":2001,"statusCode":401}"#) }
        let error = await failure { () async throws(ZiplineError) in try await client.send(HTTPRequest(.get, "/api/user")) }
        XCTAssertEqual(error, .api(status: 401, code: 2001, message: "Invalid token"))
        XCTAssertEqual(error?.isUnauthorized, true)
    }

    func testUnauthorizedCallsHook() async {
        let calls = Counter()
        let (unauthorized, _) = makeClient(onUnauthorized: { calls.increment() }) { _ in
            FixtureTransport.json(401, #"{"error":"Invalid token","code":2001,"statusCode":401}"#)
        }
        _ = await failure { () async throws(ZiplineError) in try await unauthorized.send(HTTPRequest(.get, "/api/user")) }
        XCTAssertEqual(calls.value, 1)

        let notFoundCalls = Counter()
        let (notFound, _) = makeClient(onUnauthorized: { notFoundCalls.increment() }) { _ in
            FixtureTransport.json(404, #"{"error":"File not found","code":4000}"#)
        }
        let error = await failure { () async throws(ZiplineError) in try await notFound.send(HTTPRequest(.get, "/api/user/files/x")) }
        XCTAssertEqual(error, .api(status: 404, code: 4000, message: "File not found"))
        XCTAssertEqual(notFoundCalls.value, 0)
    }

    func testHeadersAttached() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, "{}") }
        _ = try await client.send(HTTPRequest(.get, "/api/user"))
        let headers = try XCTUnwrap(transport.requests.first?.headers)
        XCTAssertEqual(headers["Authorization"], "TOK")
        XCTAssertEqual(headers["User-Agent"], "ZiplineiOS/1.2.3")
        let clientJSON = try JSONDecoder().decode([String: String].self, from: Data(try XCTUnwrap(headers["x-zipline-client"]).utf8))
        XCTAssertEqual(clientJSON, ["client": "Zipline iOS", "device": "iPhone", "ua": "ZiplineiOS/1.2.3"])
        XCTAssertNil(headers["Content-Type"])
    }

    func testJSONBodySetsContentType() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, "{}") }
        _ = try await client.send(try HTTPRequest.json(.post, "/api/user/tags", ["name": "n"]))
        XCTAssertEqual(transport.requests.first?.headers["Content-Type"], "application/json")
        XCTAssertEqual(transport.requests.first?.body, .json(Data(#"{"name":"n"}"#.utf8)))
    }

    func testNoAuthHeaderWithoutToken() async throws {
        let (client, transport) = makeClient(token: nil) { _ in FixtureTransport.json(200, "{}") }
        _ = try await client.send(HTTPRequest(.get, "/api/server/public"))
        XCTAssertNil(transport.requests.first?.headers["Authorization"])
        XCTAssertEqual(transport.requests.first?.headers["User-Agent"], "ZiplineiOS/1.2.3")
    }

    func testNonJSONErrorBody() async {
        let (client, _) = makeClient { _ in HTTPResponse(status: 502, body: Data("<html>".utf8)) }
        let error = await failure { () async throws(ZiplineError) in try await client.send(HTTPRequest(.get, "/api/user")) }
        XCTAssertEqual(error, .api(status: 502, code: nil, message: ""))
        XCTAssertEqual(error?.userMessage, "Server error (502)")
    }

    func testDecodingError() async {
        let (client, _) = makeClient { _ in FixtureTransport.json(200, "{") }
        let error = await failure { () async throws(ZiplineError) -> User in try await client.send(HTTPRequest(.get, "/api/user")) }
        guard case .decoding = error else { return XCTFail("expected .decoding, got \(String(describing: error))") }
    }

    func testTransportErrorPassesThrough() async {
        let (client, _) = makeClient { _ throws(ZiplineError) in throw .network("offline") }
        let error = await failure { () async throws(ZiplineError) in try await client.send(HTTPRequest(.get, "/api/user")) }
        XCTAssertEqual(error, .network("offline"))
    }

    func testUserMessages() {
        // errors.ts codeToHttpStatus: 1xxx → 400, 2xxx → 401.
        XCTAssertEqual(ZiplineError.api(status: 400, code: 1044, message: "").userMessage, "Incorrect username or password.")
        // 2003 (OAuth not configured) also comes with 401, but it isn't an expired session.
        XCTAssertFalse(ZiplineError.api(status: 401, code: 2003, message: "").isUnauthorized)
        XCTAssertEqual(ZiplineError.api(status: 401, code: 2003, message: "").userMessage, "This OAuth provider isn't set up on the server.")
        // A 401 without a code can only come from a proxy (every Zipline error has a code): we don't delete the login because of it.
        XCTAssertFalse(ZiplineError.api(status: 401, code: nil, message: "").isUnauthorized)
        XCTAssertTrue(ZiplineError.api(status: 403, code: 2002, message: "").isUnauthorized)
        XCTAssertEqual(ZiplineError.api(status: 429, code: nil, message: "").userMessage, "Too many attempts. Wait a few seconds.")
        XCTAssertEqual(ZiplineError.network("x").userMessage, "Can't reach the server. Check your connection.")
        XCTAssertEqual(ZiplineError.notZipline.userMessage, "This is not a Zipline v4 server.")
        XCTAssertEqual(ZiplineError.invalidServerURL.userMessage, "Invalid server address.")
        XCTAssertEqual(ZiplineError.api(status: 401, code: 2001, message: "").userMessage, "Your session has expired. Sign in again.")
        XCTAssertEqual(ZiplineError.api(status: 404, code: 4002, message: "").userMessage, "Not found. It may have been deleted.")
        XCTAssertEqual(ZiplineError.api(status: 400, code: 1052, message: "").userMessage, "The passkey isn't valid for this account.")
        XCTAssertEqual(ZiplineError.api(status: 400, code: 1039, message: "").userMessage, "This username is taken.")
        // The server sends the message as "E<code>: …" (errors.ts toJSON); the prefix isn't duplicated.
        XCTAssertEqual(ZiplineError.api(status: 400, code: 1028, message: "E1028: No files were updated.").userMessage,
                       "Server error (1028): No files were updated.")
    }

    /// Local errors: status 0 isn't from the server, the `.file` text is shown unchanged.
    func testLocalErrorMessagesHaveNoServerPrefix() {
        let native = "Native passkey isn't available for this server. Use browser sign-in."
        XCTAssertEqual(ZiplineError.api(status: 0, code: nil, message: native).userMessage, native)
        XCTAssertEqual(ZiplineError.api(status: 0, code: nil, message: "").userMessage, "An unexpected error occurred.")
        XCTAssertEqual(ZiplineError.file("Couldn't read a.png.").userMessage, "Couldn't read a.png.")
        XCTAssertFalse(ZiplineError.file("x").isUnauthorized)
        XCTAssertEqual(ZiplineError.fileTooLarge(limit: 209_715_200).userMessage, "The file is too large (max. 200 MB).")
    }

    func testPasskeyAndProtectedFileMessages() {
        // 1051: typically the server's passkey origin isn't the origin of the native clientDataJSON (https://<rpID>).
        XCTAssertTrue(ZiplineError.api(status: 400, code: 1051, message: "").userMessage.contains("origin"))
        XCTAssertTrue(ZiplineError.api(status: 400, code: 1049, message: "").userMessage.contains("origin"))
        XCTAssertEqual(ZiplineError.api(status: 400, code: 1052, message: "").userMessage, "The passkey isn't valid for this account.")
        // 3018: password-protected file without an access token (raw.ts); 3xxx also comes with 401, but it isn't an expired session.
        let locked = ZiplineError.api(status: 401, code: 3018, message: "Invalid access token provided.")
        XCTAssertFalse(locked.isUnauthorized)
        XCTAssertEqual(locked.userMessage, "The file is password protected. Enter its password.")
    }

    func testAbsoluteURL() {
        let client = ZiplineClient(server: server, token: nil, transport: FixtureTransport { _ in FixtureTransport.json(200, "{}") }, clientInfo: info)
        XCTAssertEqual(client.absoluteURL("/u/a.png").absoluteString, "https://h/u/a.png")
        XCTAssertEqual(client.absoluteURL("u/a.png").absoluteString, "https://h/u/a.png")
        XCTAssertEqual(client.absoluteURL("/u/a.png", domain: "img.x.com").absoluteString, "https://img.x.com/u/a.png")
        XCTAssertEqual(client.absoluteURL("https://o/u/a").absoluteString, "https://o/u/a")
        XCTAssertEqual(client.absoluteURL("/i/café crème.png").absoluteString, "https://h/i/caf%C3%A9%20cr%C3%A8me.png")
    }

    func testURLRequest() throws {
        let client = ZiplineClient(server: URL(string: "http://192.168.1.10:3000")!, token: "TOK",
                                   transport: FixtureTransport { _ in FixtureTransport.json(200, "{}") }, clientInfo: info)
        let request = client.urlRequest(HTTPRequest(.get, "/api/user/files",
                                                    query: [URLQueryItem(name: "searchQuery", value: "a+b c"), URLQueryItem(name: "page", value: "1")],
                                                    headers: ["Range": "bytes=0-15"], timeout: 12))
        XCTAssertEqual(request.url?.absoluteString, "http://192.168.1.10:3000/api/user/files?searchQuery=a%2Bb%20c&page=1")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.timeoutInterval, 12)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "TOK")
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"), "ZiplineiOS/1.2.3")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Range"), "bytes=0-15")
        XCTAssertNotNil(request.value(forHTTPHeaderField: "x-zipline-client"))
    }

    func testFixtureTransportRecordsRequests() async throws {
        let transport = FixtureTransport { request in FixtureTransport.json(200, #"{"path":"\#(request.path)"}"#, headers: ["X-A": "b"]) }
        let response = try await transport.send(HTTPRequest(.delete, "/x"), baseURL: server, progress: nil)
        XCTAssertEqual(response.status, 200)
        XCTAssertEqual(response.headers["content-type"], "application/json")
        XCTAssertEqual(response.headers["x-a"], "b")
        XCTAssertEqual(transport.requests.map(\.method), [.delete])
    }
}

/// The error of the call, or nil if it didn't throw.
func failure<T>(_ operation: () async throws(ZiplineError) -> T) async -> ZiplineError? {
    do throws(ZiplineError) {
        _ = try await operation()
        return nil
    } catch {
        return error
    }
}

final class Counter: Sendable {
    private let count = Mutex(0)
    func increment() { count.withLock { $0 += 1 } }
    var value: Int { count.withLock { $0 } }
}
