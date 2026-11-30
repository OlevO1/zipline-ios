import Foundation
import XCTest
import ZiplineKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Live sign-in tests (live server rules): they only read, and the temporary session opened at sign-in
/// is closed by `AuthService` itself. Skipped without the `ZIPLINE_IT_*` variables.
/// No live TOTP: it isn't enabled on the account, and enabling it on the live server is forbidden.
final class LiveAuthTests: XCTestCase {
    private struct Live {
        let service: AuthService
        let user: String
        let password: String
    }

    /// A dedicated UA used nowhere else, so the test can recognise its own session.
    private static let clientInfo = ClientInfo(device: "Linux", appVersion: "0.0.0-b1-auth-test")

    private func live() throws -> Live {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["ZIPLINE_IT_URL"], let user = environment["ZIPLINE_IT_USER"],
              let password = environment["ZIPLINE_IT_PASS"] else {
            throw XCTSkip("ZIPLINE_IT_URL / ZIPLINE_IT_USER / ZIPLINE_IT_PASS not set")
        }
        let service = AuthService(server: try ServerURL.normalize(url), transport: LiveTransport(), clientInfo: Self.clientInfo)
        return Live(service: service, user: user, password: password)
    }

    func testPasswordLoginThenPastedToken() async throws {
        let live = try live()

        let result = try await live.service.login(username: live.user, password: live.password, totpCode: nil)

        guard case .success(let credentials) = result else { return XCTFail("the account requires TOTP") }
        XCTAssertEqual(credentials.username, live.user)
        XCTAssertFalse(credentials.userID.isEmpty)
        XCTAssertGreaterThan(credentials.token.count, 100)

        // The received token works as a sign-in on its own too (the "Copy token" path), also pasted with a Bearer prefix and newline.
        let pasted = try await live.service.credentials(pastedToken: "Bearer \(credentials.token)\n")
        XCTAssertEqual(pasted, credentials)

        // The sign-in's temporary session must not remain on the server: none of them carries the test's client.
        let client = ZiplineClient(server: credentials.server, token: credentials.token, transport: LiveTransport(), clientInfo: Self.clientInfo)
        let sessions: JSONValue = try await client.send(HTTPRequest(.get, "/api/user/sessions"))
        guard case .array(let others)? = sessions["other"] else { return XCTFail("unexpected sessions response") }
        XCTAssertTrue(others.allSatisfy { $0["ua"] != nil }, "session rows have no ua field, so the filter checks nothing")
        let leftovers = (others + [sessions["current"] ?? .null]).filter { $0["ua"] == .string(Self.clientInfo.userAgent) }
        XCTAssertEqual(leftovers.count, 0, "the sign-in session was not closed")
    }

    func testWrongPassword() async throws {
        let live = try live()

        do {
            _ = try await live.service.login(username: live.user, password: "zl-ios-test-wrong-password", totpCode: nil)
            XCTFail("signed in with a wrong password")
        } catch {
            guard case .api(_, let code, _) = error else { return XCTFail("not an API error:\(error.userMessage)") }
            XCTAssertEqual(code, 1044)
            XCTAssertEqual(error.userMessage, "Incorrect username or password.")
        }
    }

    func testInvalidPastedToken() async throws {
        let live = try live()

        do {
            _ = try await live.service.credentials(pastedToken: "zl-ios-test-not-a-token")
            XCTFail("signed in with an invalid token")
        } catch {
            XCTAssertTrue(error.isUnauthorized, error.userMessage)
        }
    }
}

/// Real HTTP for the tests (the iOS `URLSessionTransport` doesn't compile on Linux). Stores no cookies.
private struct LiveTransport: HTTPTransport {
    func send(_ request: HTTPRequest, baseURL: URL, progress: ProgressHandler?) async throws(ZiplineError) -> HTTPResponse {
        var urlRequest = request.urlRequest(baseURL: baseURL)
        urlRequest.httpShouldHandleCookies = false
        do {
            let (data, response) = try await URLSession(configuration: .ephemeral).data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else { throw ZiplineError.network("not an HTTP response") }
            var headers: [String: String] = [:]
            for (name, value) in http.allHeaderFields { headers["\(name)"] = "\(value)" }
            return HTTPResponse(status: http.statusCode, headers: headers, body: data)
        } catch {
            throw .network("\(type(of: error))")
        }
    }
}
