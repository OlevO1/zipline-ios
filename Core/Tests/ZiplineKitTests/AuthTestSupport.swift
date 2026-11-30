import Foundation
import XCTest
import ZiplineKit

/// Shared helpers for the auth tests.
enum AuthFixture {
    static let server = URL(string: "https://zip.example.com")!
    static let clientInfo = ClientInfo(device: "iPhone", appVersion: "1.0.0")
    static let userJSON = #"{"user":{"id":"1","username":"u","role":"USER"}}"#
    static let sessionCookie = ["set-cookie": "zipline_session=abc; Path=/; HttpOnly; SameSite=Lax"]
    static let credentials = Credentials(server: server, token: "T", userID: "1", username: "u", role: .user)

    /// "METHOD /path" → response; anything not in the table is 404.
    static func transport(_ routes: [String: HTTPResponse]) -> FixtureTransport {
        FixtureTransport { request in
            routes["\(request.method.rawValue) \(request.path)"]
                ?? FixtureTransport.json(404, #"{"error":"no route","code":4000,"statusCode":404}"#)
        }
    }

    /// The three requests of the session → token exchange.
    static let exchange: [String: HTTPResponse] = [
        "GET /api/user/token": FixtureTransport.json(200, #"{"token":"T"}"#),
        "GET /api/user": FixtureTransport.json(200, userJSON),
        "GET /api/auth/logout": FixtureTransport.json(200, #"{"loggedOut":true}"#),
    ]

    static func service(_ transport: FixtureTransport) -> AuthService {
        AuthService(server: server, transport: transport, clientInfo: clientInfo)
    }
}

extension HTTPRequest {
    var route: String { "\(method.rawValue) \(path)" }

    /// Header names are case-insensitive.
    func header(_ name: String) -> String? {
        headers.first { $0.key.lowercased() == name.lowercased() }?.value
    }

    var jsonBody: [String: JSONValue]? {
        guard case .json(let data) = body else { return nil }
        return try? JSONDecoder().decode([String: JSONValue].self, from: data)
    }
}

func assertThrowsZipline<T>(
    _ expression: @autoclosure () async throws -> T,
    file: StaticString = #filePath, line: UInt = #line,
    _ check: (ZiplineError) -> Void
) async {
    do {
        _ = try await expression()
        XCTFail("did not throw", file: file, line: line)
    } catch let error as ZiplineError {
        check(error)
    } catch {
        XCTFail("unexpected error:\(error)", file: file, line: line)
    }
}
