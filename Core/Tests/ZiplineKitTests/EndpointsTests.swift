import Foundation
import XCTest
import ZiplineKit

/// Shared helpers for the endpoint tests (AdminEndpointsTests uses them too).
class EndpointTestCase: XCTestCase {
    let server = URL(string: "https://h")!

    func makeClient(_ respond: @escaping @Sendable (HTTPRequest) -> HTTPResponse = { _ in FixtureTransport.json(200, "{}") })
        -> (ZiplineClient, FixtureTransport) {
        let transport = FixtureTransport { request in respond(request) }
        return (ZiplineClient(server: server, token: "TOK", transport: transport,
                              clientInfo: ClientInfo(device: "iPhone", appVersion: "1.2.3")), transport)
    }

    func json(_ string: String) -> JSONValue {
        try! ZiplineJSON.decoder.decode(JSONValue.self, from: Data(string.utf8))
    }

    func body(_ request: HTTPRequest?) -> JSONValue? {
        guard case .json(let data) = request?.body else { return nil }
        return try? ZiplineJSON.decoder.decode(JSONValue.self, from: data)
    }

    func query(_ request: HTTPRequest?) -> [String] {
        (request?.query ?? []).map { "\($0.name)=\($0.value ?? "")" }
    }

    func assertRequest(_ request: HTTPRequest?, _ method: HTTPMethod, _ path: String, query expectedQuery: [String] = [],
                       body expectedBody: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(request?.method, method, file: file, line: line)
        XCTAssertEqual(request?.path, path, file: file, line: line)
        XCTAssertEqual(query(request), expectedQuery, file: file, line: line)
        XCTAssertEqual(body(request), expectedBody.map(json), file: file, line: line)
    }
}

final class EndpointsTests: EndpointTestCase {
    func testFiles() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("files-page")) }
        let page = try await client.files(FileQuery())
        XCTAssertEqual(page.page.count, try fixtureJSON("files-page")["page"]?.arrayValue.count)
        assertRequest(transport.requests.last, .get, "/api/user/files",
                      query: ["page=1", "perpage=50", "filter=none", "sortBy=createdAt", "order=desc"])
    }

    func testFileUpdate() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("file")) }
        _ = try await client.updateFile(id: "X", FilePatch(favorite: true))
        assertRequest(transport.requests.last, .patch, "/api/user/files/X", body: #"{"favorite":true}"#)
    }

    func testUpdateFileClearPassword() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("file")) }
        _ = try await client.updateFile(id: "X", FilePatch(password: .clear))
        assertRequest(transport.requests.last, .patch, "/api/user/files/X", body: #"{"password":null}"#)
    }

    /// The PATCH response has no `password` (file.ts fileColumns, no extra): known from the patch, otherwise nil.
    func testUpdateFilePasswordFlagFromPatch() async throws {
        let noPassword = #"{"id":"X","name":"a.png","type":"image/png","size":1,"createdAt":"2026-11-29T18:20:00Z"}"#
        let (client, _) = makeClient { _ in FixtureTransport.json(200, noPassword) }
        let set = try await client.updateFile(id: "X", FilePatch(password: .set("p")))
        XCTAssertEqual(set.password, true)
        let cleared = try await client.updateFile(id: "X", FilePatch(password: .clear))
        XCTAssertEqual(cleared.password, false)
        let renamed = try await client.updateFile(id: "X", FilePatch(name: "b.png"))
        XCTAssertNil(renamed.password)
    }

    func testSetFavorite() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, #"{"count":2}"#) }
        try await client.setFavorite(["a", "b"], true)
        assertRequest(transport.requests.last, .patch, "/api/user/files/transaction", body: #"{"files":["a","b"],"favorite":true}"#)
    }

    func testMoveFiles() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, #"{"count":1}"#) }
        try await client.moveFiles(["a"], toFolder: "F")
        assertRequest(transport.requests.last, .patch, "/api/user/files/transaction", body: #"{"files":["a"],"folder":"F"}"#)
    }

    func testDeleteFiles() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, #"{"count":1}"#) }
        try await client.deleteFiles(["a"], alsoFromStorage: true)
        assertRequest(transport.requests.last, .delete, "/api/user/files/transaction", body: #"{"files":["a"],"delete_datasourceFiles":true}"#)
        try await client.deleteFiles(["a"], alsoFromStorage: false)
        assertRequest(transport.requests.last, .delete, "/api/user/files/transaction", body: #"{"files":["a"],"delete_datasourceFiles":false}"#)
    }

    func testRawRequest() {
        let (client, _) = makeClient()
        assertRequest(client.rawRequest(fileID: "X"), .get, "/api/user/files/X/raw")
        assertRequest(client.rawRequest(fileID: "X", download: true), .get, "/api/user/files/X/raw", query: ["download=true"])
        assertRequest(client.rawRequest(fileID: "X", accessToken: "T"), .get, "/api/user/files/X/raw", query: ["token=T"])
        let urlRequest = client.urlRequest(client.rawRequest(fileID: "X"))
        XCTAssertEqual(urlRequest.value(forHTTPHeaderField: "Authorization"), "TOK")
        XCTAssertEqual(urlRequest.url?.absoluteString, "https://h/api/user/files/X/raw")
    }

    func testThumbnailRequest() {
        let (client, _) = makeClient()
        let video = ZiplineFile(id: "X", name: "v.mp4", type: "video/mp4", size: 1, createdAt: Date(), thumbnail: Thumbnail(path: ".thumbnail.X.jpg"))
        assertRequest(client.thumbnailRequest(for: video), .get, "/api/user/files/.thumbnail.X.jpg/raw")
        XCTAssertNil(client.thumbnailRequest(for: ZiplineFile(id: "Y", name: "a.png", type: "image/png", size: 1, createdAt: Date())))
    }

    func testFileAccessToken() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, #"{"success":true,"token":"ACCESS"}"#) }
        let token = try await client.fileAccessToken(id: "X", password: "p")
        XCTAssertEqual(token, "ACCESS")
        assertRequest(transport.requests.last, .post, "/api/user/files/X/password", body: #"{"password":"p"}"#)
    }

    func testPublicURL() {
        let (client, _) = makeClient()
        let withURL = ZiplineFile(id: "X", name: "a.png", type: "image/png", size: 1, createdAt: Date(), url: "/u/a.png")
        let withoutURL = ZiplineFile(id: "X", name: "a.png", type: "image/png", size: 1, createdAt: Date())
        XCTAssertEqual(client.publicURL(for: withURL, routes: nil).absoluteString, "https://h/u/a.png")
        XCTAssertEqual(client.publicURL(for: withoutURL, routes: WebSettings(filesRoute: "/i", urlsRoute: "/go")).absoluteString, "https://h/i/a.png")
        XCTAssertEqual(client.publicURL(for: withoutURL, routes: nil).absoluteString, "https://h/u/a.png")
        XCTAssertEqual(client.publicURL(for: withURL, routes: nil, domain: "d").absoluteString, "https://d/u/a.png")
        let absolute = ZiplineFile(id: "X", name: "a.png", type: "image/png", size: 1, createdAt: Date(), url: "https://o/i/a.png")
        XCTAssertEqual(client.publicURL(for: absolute, routes: nil).absoluteString, "https://o/i/a.png")
    }

    func testFolders() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("folders")) }
        let folders = try await client.folders(rootOnly: true)
        XCTAssertEqual(folders.count, try fixtureJSON("folders").arrayValue.count)
        assertRequest(transport.requests.last, .get, "/api/user/folders", query: ["root=true", "noincl=true"])
        _ = try await client.folders(parentID: "P", includeFiles: true)
        assertRequest(transport.requests.last, .get, "/api/user/folders", query: ["parentId=P"])
    }

    func testCreateFolder() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("folder")) }
        _ = try await client.createFolder(name: "N", isPublic: false, parentID: "P")
        assertRequest(transport.requests.last, .post, "/api/user/folders", body: #"{"name":"N","isPublic":false,"parentId":"P"}"#)
        _ = try await client.createFolder(name: "N", isPublic: true, parentID: nil)
        assertRequest(transport.requests.last, .post, "/api/user/folders", body: #"{"name":"N","isPublic":true}"#)
    }

    func testUpdateFolder() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("folder")) }
        _ = try await client.updateFolder(id: "F", FolderPatch(name: "M", parentId: .clear))
        assertRequest(transport.requests.last, .patch, "/api/user/folders/F", body: #"{"name":"M","parentId":null}"#)
    }

    func testRemoveFile() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("folder")) }
        try await client.removeFile("X", fromFolder: "F")
        assertRequest(transport.requests.last, .delete, "/api/user/folders/F", body: #"{"delete":"file","id":"X"}"#)
    }

    func testDeleteFolderCascadeFiles() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, #"{"success":true}"#) }
        try await client.deleteFolder(id: "F", children: .cascadeFiles, targetFolderID: nil)
        assertRequest(transport.requests.last, .delete, "/api/user/folders/F", body: #"{"delete":"folder","childrenAction":"cascade-files"}"#)
        try await client.deleteFolder(id: "F", children: .folder, targetFolderID: "T")
        assertRequest(transport.requests.last, .delete, "/api/user/folders/F", body: #"{"delete":"folder","childrenAction":"folder","targetFolderId":"T"}"#)
    }

    func testFolderExportAndPublicURL() {
        let (client, _) = makeClient()
        assertRequest(client.folderExportRequest(id: "F"), .get, "/api/user/folders/F/export")
        XCTAssertEqual(client.publicFolderURL(id: "F").absoluteString, "https://h/folder/F")
    }

    func testTags() async throws {
        let (client, transport) = makeClient { request in
            FixtureTransport.json(200, request.method == .get ? "[\(try! fixture("tag"))]" : request.method == .delete ? #"{"success":true}"# : try! fixture("tag"))
        }
        do { let value = try await client.tags().first?.fileCount; XCTAssertEqual(value, try fixtureJSON("tag")["files"].map { $0.arrayValue.count }) }
        assertRequest(transport.requests.last, .get, "/api/user/tags")
        _ = try await client.createTag(name: "n", colorHex: "#ff0000")
        assertRequest(transport.requests.last, .post, "/api/user/tags", body: ##"{"name":"n","color":"#ff0000"}"##)
        _ = try await client.updateTag(id: "T", name: nil, colorHex: "#00ff00")
        assertRequest(transport.requests.last, .patch, "/api/user/tags/T", body: ##"{"color":"#00ff00"}"##)
        try await client.deleteTag(id: "T")
        assertRequest(transport.requests.last, .delete, "/api/user/tags/T")
    }

    func testCreateShortURL() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("short-url")) }
        let short = try await client.createShortURL(ShortURLRequest(destination: URL(string: "https://a.b/c")!, vanity: "v", maxViews: 5, password: "p"))
        XCTAssertEqual(short.code, try fixtureJSON("short-url")["code"]?.stringValue)
        let request = transport.requests.last
        assertRequest(request, .post, "/api/user/urls", body: #"{"destination":"https://a.b/c","vanity":"v","enabled":true}"#)
        XCTAssertEqual(request?.headers["x-zipline-max-views"], "5")
        XCTAssertEqual(request?.headers["x-zipline-password"], "p")
        XCTAssertNil(request?.headers["x-zipline-domain"])

        _ = try await client.createShortURL(ShortURLRequest(destination: URL(string: "https://a.b/c")!, enabled: false, domain: "d.example"))
        assertRequest(transport.requests.last, .post, "/api/user/urls", body: #"{"destination":"https://a.b/c","enabled":false}"#)
        XCTAssertEqual(transport.requests.last?.headers["x-zipline-domain"], "d.example")
        XCTAssertNil(transport.requests.last?.headers["x-zipline-max-views"])
    }

    func testUpdateShortURLClearVanity() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("short-url")) }
        _ = try await client.updateShortURL(id: "U", ShortURLPatch(vanity: .clear))
        assertRequest(transport.requests.last, .patch, "/api/user/urls/U", body: #"{"vanity":null}"#)
        try await client.deleteShortURL(id: "U")
        assertRequest(transport.requests.last, .delete, "/api/user/urls/U")
    }

    func testShortURLSearch() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, "[\(try! fixture("short-url"))]") }
        _ = try await client.shortURLs(field: .vanity, query: "ab")
        assertRequest(transport.requests.last, .get, "/api/user/urls", query: ["searchField=vanity", "searchQuery=ab"])
        do { let value = try await client.shortURLs().count; XCTAssertEqual(value, 1) }
        assertRequest(transport.requests.last, .get, "/api/user/urls")
        _ = try await client.shortURLs(field: .code, query: " ")
        assertRequest(transport.requests.last, .get, "/api/user/urls")
    }

    func testShortURLPublicURL() {
        let (client, _) = makeClient()
        let withURL = ShortURL(id: "U", code: "c0de", destination: "https://a.b", url: "https://h/go/v")
        XCTAssertEqual(client.publicURL(for: withURL, routes: nil).absoluteString, "https://h/go/v")
        let vanity = ShortURL(id: "U", code: "c0de", destination: "https://a.b", vanity: "v")
        XCTAssertEqual(client.publicURL(for: vanity, routes: WebSettings(filesRoute: "/i", urlsRoute: "/l")).absoluteString, "https://h/l/v")
        let plain = ShortURL(id: "U", code: "c0de", destination: "https://a.b")
        XCTAssertEqual(client.publicURL(for: plain, routes: nil).absoluteString, "https://h/go/c0de")
    }

    func testMe() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("user")) }
        do { let value = try await client.me().username; XCTAssertEqual(value, "user") }
        assertRequest(transport.requests.last, .get, "/api/user")
    }

    func testUpdateMe() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, try! fixture("user")) }
        _ = try await client.updateMe(UserPatch(password: "n", currentPassword: "o"))
        assertRequest(transport.requests.last, .patch, "/api/user", body: #"{"password":"n","currentPassword":"o"}"#)
    }

    func testAvatar() async throws {
        let (raw, rawTransport) = makeClient { _ in HTTPResponse(status: 200, headers: ["content-type": "text/plain"], body: Data("data:image/png;base64,AAA".utf8)) }
        do { let value = try await raw.avatarDataURL(); XCTAssertEqual(value, "data:image/png;base64,AAA") }
        assertRequest(rawTransport.requests.last, .get, "/api/user/avatar")
        let (quoted, _) = makeClient { _ in FixtureTransport.json(200, #""data:image/png;base64,BBB""#) }
        do { let value = try await quoted.avatarDataURL(); XCTAssertEqual(value, "data:image/png;base64,BBB") }
        let (missing, _) = makeClient { _ in FixtureTransport.json(404, #"{"error":"E9002: Not found","code":9002,"statusCode":404}"#) }
        do { let value = try await missing.avatarDataURL(); XCTAssertNil(value) }
    }

    func testStatsAndActivity() async throws {
        let (client, transport) = makeClient { request in
            FixtureTransport.json(200, try! fixture(request.path == "/api/user/stats" ? "user-stats" : "activity"))
        }
        do { let value = try await client.userStats().filesUploaded; XCTAssertEqual(value, try fixtureJSON("user-stats")["filesUploaded"]?.intValue) }
        assertRequest(transport.requests.last, .get, "/api/user/stats")
        do { let value = try await client.activity().map(\.logins); XCTAssertEqual(value, try fixtureJSON("activity")["series"]?.arrayValue.compactMap { $0["logins"]?.intValue }) }
        assertRequest(transport.requests.last, .get, "/api/user/activity")
    }

    func testSessions() async throws {
        let response = #"{"current":{"id":"C","client":"Zipline iOS"},"other":[{"id":"O1"},{"id":"O2"}]}"#
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, response) }
        let sessions = try await client.sessions()
        XCTAssertEqual(sessions.map(\.id), ["C", "O1", "O2"])
        XCTAssertEqual(sessions.map(\.current), [true, false, false])
        assertRequest(transport.requests.last, .get, "/api/user/sessions")
        try await client.revokeSession(id: "S")
        assertRequest(transport.requests.last, .delete, "/api/user/sessions", body: #"{"sessionId":"S"}"#)
        try await client.revokeOtherSessions()
        assertRequest(transport.requests.last, .delete, "/api/user/sessions", body: #"{"all":true}"#)

        let (tokenOnly, _) = makeClient { _ in FixtureTransport.json(200, try! fixture("sessions")) }
        do { let value = try await tokenOnly.sessions().map(\.current); XCTAssertEqual(value, try fixtureJSON("sessions")["other"]?.arrayValue.map { _ in false }) }
    }

    func testToken() async throws {
        let (client, transport) = makeClient { request in
            FixtureTransport.json(200, request.method == .get ? #"{"token":"T"}"# : #"{"user":{"id":"a","username":"u","role":"USER"},"token":"NEW"}"#)
        }
        do { let value = try await client.token(); XCTAssertEqual(value, "T") }
        assertRequest(transport.requests.last, .get, "/api/user/token")
        do { let value = try await client.resetToken(); XCTAssertEqual(value, "NEW") }
        assertRequest(transport.requests.last, .patch, "/api/user/token")
        let (empty, _) = makeClient { _ in FixtureTransport.json(200, "{}") }
        let error = await failure { () async throws(ZiplineError) in try await empty.token() }
        guard case .decoding = error else { return XCTFail("\(String(describing: error))") }
    }

    func testTOTP() async throws {
        let (enroll, enrollTransport) = makeClient { _ in FixtureTransport.json(200, try! fixture("totp-enroll")) }
        do { let value = try await enroll.totpState(); XCTAssertEqual(value, .enrollment(secret: "JBSWY3DPEHPK3PXP", qrCodeDataURL: "data:image/png;base64,iVBORw0KGgo=")) }
        assertRequest(enrollTransport.requests.last, .get, "/api/user/mfa/totp")
        let (enabled, transport) = makeClient { request in
            FixtureTransport.json(200, request.method == .get ? #"{"enabled":true}"# : #"{"id":"a","username":"u","role":"USER","totpEnabled":true}"#)
        }
        do { let value = try await enabled.totpState(); XCTAssertEqual(value, .enabled) }
        try await enabled.enableTOTP(secret: "S", code: "123456")
        assertRequest(transport.requests.last, .post, "/api/user/mfa/totp", body: #"{"code":"123456","secret":"S"}"#)
        try await enabled.disableTOTP(code: "123456")
        assertRequest(transport.requests.last, .delete, "/api/user/mfa/totp", body: #"{"code":"123456"}"#)
    }

    func testPasskeys() async throws {
        let (client, transport) = makeClient { request in
            switch (request.method, request.path) {
            case (.get, "/api/user/mfa/passkey"): FixtureTransport.json(200, try! fixture("passkeys"))
            case (.get, _): FixtureTransport.json(200, #"{"challenge":"Y2g","rp":{"id":"h","name":"Zipline"}}"#)
            default: FixtureTransport.json(200, #"{"id":"a","username":"u","role":"USER"}"#)
            }
        }
        do { let value = try await client.passkeys().map(\.name); XCTAssertEqual(value, ["iPhone"]) }
        assertRequest(transport.requests.last, .get, "/api/user/mfa/passkey")
        do { let value = try await client.passkeyRegistrationOptions()["challenge"]; XCTAssertEqual(value, .string("Y2g")) }
        assertRequest(transport.requests.last, .get, "/api/user/mfa/passkey/options")
        try await client.registerPasskey(name: "iPhone", response: json(#"{"id":"cred","type":"public-key"}"#))
        assertRequest(transport.requests.last, .post, "/api/user/mfa/passkey", body: #"{"response":{"id":"cred","type":"public-key"},"name":"iPhone"}"#)
        try await client.deletePasskey(id: "K")
        assertRequest(transport.requests.last, .delete, "/api/user/mfa/passkey", body: #"{"id":"K"}"#)
    }

    func testOAuth() async throws {
        let (client, transport) = makeClient { _ in FixtureTransport.json(200, #"[{"provider":"GITHUB","username":"gh"}]"#) }
        do { let value = try await client.linkedOAuth(); XCTAssertEqual(value, [LinkedOAuth(provider: "GITHUB", username: "gh")]) }
        assertRequest(transport.requests.last, .get, "/api/auth/oauth")
        try await client.unlinkOAuth(provider: "DISCORD")
        assertRequest(transport.requests.last, .delete, "/api/auth/oauth", body: #"{"provider":"DISCORD"}"#)
    }

    func testExports() async throws {
        let (client, transport) = makeClient { request in
            switch request.method {
            case .get: FixtureTransport.json(200, try! fixture("export"))
            case .post: FixtureTransport.json(200, #"{"running":true}"#)
            default: FixtureTransport.json(200, #"{"deleted":true}"#)
            }
        }
        do { let value = try await client.exports().first?.files; XCTAssertEqual(value, 42) }
        assertRequest(transport.requests.last, .get, "/api/user/export")
        try await client.startExport()
        assertRequest(transport.requests.last, .post, "/api/user/export")
        try await client.deleteExport(id: "E")
        assertRequest(transport.requests.last, .delete, "/api/user/export", query: ["id=E"])
        assertRequest(client.exportDownloadRequest(id: "E"), .get, "/api/user/export", query: ["id=E"])
    }
}
