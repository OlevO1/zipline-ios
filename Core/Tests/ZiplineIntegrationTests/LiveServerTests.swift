import Foundation
import XCTest
import ZiplineKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Live tests against a live server (ZIPLINE_IT_URL). Live server rules (mandatory):
/// - reading anywhere, writing only to own objects named `zl-ios-test-`, and deleting only own IDs;
/// - nothing from the forbidden list (server settings, maintenance, users, token reset, TOTP, sessions, export);
/// - the temporary sign-in session is closed by `AuthService`.
/// Skipped without `ZIPLINE_IT_URL` / `ZIPLINE_IT_USER` / `ZIPLINE_IT_PASS`.
/// `ZIPLINE_IT_RECORD=1`: responses are anonymized and written under `ZiplineKitTests/Fixtures/`.
final class LiveServerTests: XCTestCase {
    private static let clientInfo = ClientInfo(device: "Linux", appVersion: "0.0.0-b2-live-test")
    private let prefix = "zl-ios-test-"

    func testLiveServer() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["ZIPLINE_IT_URL"], let user = environment["ZIPLINE_IT_USER"],
              let password = environment["ZIPLINE_IT_PASS"] else {
            throw XCTSkip("ZIPLINE_IT_URL / ZIPLINE_IT_USER / ZIPLINE_IT_PASS not set")
        }
        let recorder = environment["ZIPLINE_IT_RECORD"] == "1" ? Recorder() : nil
        let transport = LiveTransport(recorder: recorder)
        let server = try ServerURL.normalize(url)

        // 1. Sign in (AuthService), token.
        let config = try await ZiplineClient.probe(server, transport: transport, clientInfo: Self.clientInfo)
        let auth = AuthService(server: server, transport: transport, clientInfo: Self.clientInfo)
        guard case .success(let credentials) = try await auth.login(username: user, password: password, totpCode: nil) else {
            return XCTFail("the account requires TOTP; it must not be turned off on the live server")
        }
        let unauthorized = Flag()
        let client = ZiplineClient(server: server, token: credentials.token, transport: transport,
                                   clientInfo: Self.clientInfo, onUnauthorized: { unauthorized.set() })

        // 2. Read only.
        try await readOnly(client, config: config, isAdmin: credentials.role.isAdmin)

        // 3. Write only with own objects named zl-ios-test-; each one is deleted.
        let tag = UUID().uuidString.prefix(8).lowercased()
        try await folderRoundTrip(client, name: prefix + tag)
        try await tagRoundTrip(client, name: prefix + tag)
        try await shortURLRoundTrip(client, vanity: prefix + tag)

        XCTAssertFalse(unauthorized.value, "got a 401 from the live server")
        if let recorder { try recorder.writeFixtures() }
    }

    private func readOnly(_ client: ZiplineClient, config: ServerPublicConfig, isAdmin: Bool) async throws {
        _ = try await client.serverPublic()
        let routes = try await client.webSettings()
        XCTAssertTrue(routes.filesRoute.hasPrefix("/"))
        do {
            let version = try await client.version()
            XCTAssertFalse(version.version.isEmpty)
        } catch ZiplineError.api(_, 6001, _) {
            // The server couldn't reach GitHub for the update check; the endpoint itself works.
        }

        var query = FileQuery()
        query.perPage = 5
        let page = try await client.files(query)
        var media = query
        media.mediaOnly = true
        media.favoritesOnly = true
        _ = try await client.files(media)
        if let file = page.page.first {
            XCTAssertEqual(client.publicURL(for: file, routes: routes).host, client.server.host)
        }

        _ = try await client.userStats()
        let days = try await client.activity()
        XCTAssertFalse(days.isEmpty)
        let folders = try await client.folders()
        _ = try await client.folders(rootOnly: true)
        XCTAssertTrue(folders.allSatisfy { !$0.id.isEmpty })
        _ = try await client.tags()
        _ = try await client.shortURLs()
        _ = try await client.sessions()
        _ = try await client.linkedOAuth()
        _ = try await client.exports()
        _ = try await client.avatarDataURL()
        let me = try await client.me()
        XCTAssertFalse(me.id.isEmpty)
        if config.mfa.passkeys { _ = try await client.passkeys() }

        // Range on the raw endpoint (video, text preview), on a file without a password.
        if let file = page.page.first(where: { $0.password != true && $0.size > 16 }) {
            var raw = client.rawRequest(fileID: file.id)
            raw.headers["Range"] = "bytes=0-15"
            let response = try await client.send(raw)
            XCTAssertEqual(response.status, 206)
            XCTAssertEqual(response.body.count, 16)
        }

        guard isAdmin else { return }
        _ = try await client.users()
        _ = try await client.invites()
        do {
            _ = try await client.serverStats(from: Date().addingTimeInterval(-7 * 86_400), to: Date(), all: false)
        } catch ZiplineError.api(_, 3001, _) {
            // Metrics are disabled on the server.
        }
        let status = try await client.serverStatus()
        XCTAssertNotNil(status["storage"])
        _ = try await client.zeroByteFiles()
        let settings = try await client.serverSettings()
        XCTAssertNotNil(settings["coreReturnHttpsUrls"])
    }

    private func folderRoundTrip(_ client: ZiplineClient, name: String) async throws {
        let folder = try await client.createFolder(name: name, isPublic: false, parentID: nil)
        XCTAssertEqual(folder.name, name)
        do {
            let renamed = try await client.updateFolder(id: folder.id, FolderPatch(name: name + "-renamed"))
            XCTAssertEqual(renamed.name, name + "-renamed")
            let listed = try await client.folders()
            XCTAssertTrue(listed.contains { $0.id == folder.id && $0.name == name + "-renamed" })
        } catch {
            try? await client.deleteFolder(id: folder.id, children: .root, targetFolderID: nil)
            throw error
        }
        try await client.deleteFolder(id: folder.id, children: .root, targetFolderID: nil)
        let left = try await client.folders()
        XCTAssertFalse(left.contains { $0.id == folder.id }, "the test folder was left behind")
    }

    private func tagRoundTrip(_ client: ZiplineClient, name: String) async throws {
        let tag = try await client.createTag(name: name, colorHex: "#123456")
        XCTAssertEqual(tag.color, "#123456")
        do {
            let updated = try await client.updateTag(id: tag.id, name: nil, colorHex: "#654321")
            XCTAssertEqual(updated.color, "#654321")
            XCTAssertEqual(updated.name, name)
        } catch {
            try? await client.deleteTag(id: tag.id)
            throw error
        }
        try await client.deleteTag(id: tag.id)
        let left = try await client.tags()
        XCTAssertFalse(left.contains { $0.id == tag.id }, "the test tag was left behind")
    }

    private func shortURLRoundTrip(_ client: ZiplineClient, vanity: String) async throws {
        let request = ShortURLRequest(destination: URL(string: "https://example.com/\(vanity)")!, vanity: vanity, maxViews: 5)
        let short = try await client.createShortURL(request)
        XCTAssertEqual(short.vanity, vanity)
        XCTAssertEqual(short.maxViews, 5)
        do {
            XCTAssertEqual(client.publicURL(for: short, routes: nil).host, client.server.host)
            let cleared = try await client.updateShortURL(id: short.id, ShortURLPatch(vanity: .clear))
            XCTAssertNil(cleared.vanity)
            let found = try await client.shortURLs(field: .code, query: short.code)
            XCTAssertTrue(found.contains { $0.id == short.id })
        } catch {
            try? await client.deleteShortURL(id: short.id)
            throw error
        }
        try await client.deleteShortURL(id: short.id)
        let left = try await client.shortURLs()
        XCTAssertFalse(left.contains { $0.id == short.id }, "the test link was left behind")
    }
}

/// Real HTTP (the iOS `URLSessionTransport` doesn't compile on Linux). Stores no cookies.
private struct LiveTransport: HTTPTransport {
    let recorder: Recorder?

    func send(_ request: HTTPRequest, baseURL: URL, progress: ProgressHandler?) async throws(ZiplineError) -> HTTPResponse {
        var urlRequest = request.urlRequest(baseURL: baseURL)
        urlRequest.httpShouldHandleCookies = false
        do {
            let (data, response) = try await URLSession(configuration: .ephemeral).data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else { throw ZiplineError.network("not an HTTP response") }
            var headers: [String: String] = [:]
            for (name, value) in http.allHeaderFields { headers["\(name)"] = "\(value)" }
            let result = HTTPResponse(status: http.statusCode, headers: headers, body: data)
            recorder?.record(request, result)
            return result
        } catch {
            throw .network("\(type(of: error))")
        }
    }
}

private final class Flag: @unchecked Sendable {
    // @unchecked: the lock protects the single Bool.
    private let lock = NSLock()
    private var flag = false
    func set() { lock.withLock { flag = true } }
    var value: Bool { lock.withLock { flag } }
}
