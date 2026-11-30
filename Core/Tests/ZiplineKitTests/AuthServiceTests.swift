import Foundation
import XCTest
import ZiplineKit

final class AuthServiceTests: XCTestCase {
    private func loginRoutes(_ login: HTTPResponse) -> [String: HTTPResponse] {
        AuthFixture.exchange.merging(["POST /api/auth/login": login]) { $1 }
    }

    private let loggedIn = FixtureTransport.json(200, AuthFixture.userJSON, headers: AuthFixture.sessionCookie)

    func testLoginWithoutTOTP() async throws {
        let transport = AuthFixture.transport(loginRoutes(loggedIn))

        let result = try await AuthFixture.service(transport).login(username: "u", password: "p", totpCode: nil)

        XCTAssertEqual(result, .success(AuthFixture.credentials))
        let requests = transport.requests
        XCTAssertEqual(requests.map(\.route), [
            "POST /api/auth/login", "GET /api/user/token", "GET /api/user", "GET /api/auth/logout",
        ])
        XCTAssertEqual(requests[0].jsonBody, ["username": .string("u"), "password": .string("p")])
        XCTAssertEqual(requests[1].header("Cookie"), "zipline_session=abc")
        XCTAssertNil(requests[1].header("Authorization"))
        XCTAssertEqual(requests[2].header("Authorization"), "T")
        XCTAssertNil(requests[2].header("Cookie"))
        XCTAssertEqual(requests[3].header("Cookie"), "zipline_session=abc")
        for request in requests {
            XCTAssertEqual(request.header("x-zipline-client"), AuthFixture.clientInfo.headerValue, request.route)
        }
    }

    func testLoginNeedsTOTP() async throws {
        let transport = AuthFixture.transport(loginRoutes(FixtureTransport.json(200, #"{"totp":true}"#)))

        let result = try await AuthFixture.service(transport).login(username: "u", password: "p", totpCode: nil)

        XCTAssertEqual(result, .needsTOTP)
        XCTAssertEqual(transport.requests.map(\.route), ["POST /api/auth/login"])
    }

    func testLoginWithTOTPCode() async throws {
        let transport = AuthFixture.transport(loginRoutes(loggedIn))

        let result = try await AuthFixture.service(transport).login(username: "u", password: "p", totpCode: "123456")

        XCTAssertEqual(result, .success(AuthFixture.credentials))
        XCTAssertEqual(transport.requests[0].jsonBody, [
            "username": .string("u"), "password": .string("p"), "code": .string("123456"),
        ])
    }

    func testInvalidTOTP() async {
        let transport = AuthFixture.transport(loginRoutes(
            FixtureTransport.json(400, #"{"error":"Invalid code","code":1045,"statusCode":400}"#)))

        await assertThrowsZipline(try await AuthFixture.service(transport).login(username: "u", password: "p", totpCode: "000000")) {
            XCTAssertEqual($0.userMessage, "Incorrect code.")
        }
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testInvalidCredentials() async {
        let transport = AuthFixture.transport(loginRoutes(
            FixtureTransport.json(400, #"{"error":"Invalid username or password","code":1044,"statusCode":400}"#)))

        await assertThrowsZipline(try await AuthFixture.service(transport).login(username: "u", password: "x", totpCode: nil)) {
            XCTAssertEqual($0.userMessage, "Incorrect username or password.")
        }
    }

    func testRateLimited() async {
        let transport = AuthFixture.transport(loginRoutes(
            FixtureTransport.json(429, #"{"error":"Rate limit exceeded, retry in 7 seconds","statusCode":429}"#)))

        await assertThrowsZipline(try await AuthFixture.service(transport).login(username: "u", password: "p", totpCode: nil)) {
            XCTAssertEqual($0.userMessage, "Too many attempts. Wait a few seconds.")
        }
    }

    func testMissingSessionCookie() async {
        let transport = AuthFixture.transport(loginRoutes(FixtureTransport.json(200, AuthFixture.userJSON)))

        await assertThrowsZipline(try await AuthFixture.service(transport).login(username: "u", password: "p", totpCode: nil)) {
            guard case .decoding = $0 else { return XCTFail("not .decoding:\($0)") }
        }
        XCTAssertEqual(transport.requests.count, 1)
    }

    func testLogoutFailureIgnored() async throws {
        var routes = loginRoutes(loggedIn)
        routes["GET /api/auth/logout"] = FixtureTransport.json(500, #"{"error":"boom","statusCode":500}"#)
        let transport = AuthFixture.transport(routes)

        let result = try await AuthFixture.service(transport).login(username: "u", password: "p", totpCode: nil)

        XCTAssertEqual(result, .success(AuthFixture.credentials))
    }

    /// If the token exchange fails, the temporary session is still closed, and the original error is propagated.
    func testExchangeFailureStillLogsOut() async {
        var routes = loginRoutes(loggedIn)
        routes["GET /api/user/token"] = FixtureTransport.json(500, #"{"error":"boom","code":9004,"statusCode":500}"#)
        let transport = AuthFixture.transport(routes)

        await assertThrowsZipline(try await AuthFixture.service(transport).login(username: "u", password: "p", totpCode: nil)) {
            XCTAssertEqual($0, .api(status: 500, code: 9004, message: "boom"))
        }
        XCTAssertEqual(transport.requests.map(\.route), ["POST /api/auth/login", "GET /api/user/token", "GET /api/auth/logout"])
    }

    func testRegisterWithInvite() async throws {
        let routes = AuthFixture.exchange.merging(["POST /api/auth/register": loggedIn]) { $1 }
        let transport = AuthFixture.transport(routes)

        let result = try await AuthFixture.service(transport).register(username: "u", password: "p", inviteCode: "INV")

        XCTAssertEqual(result, .success(AuthFixture.credentials))
        XCTAssertEqual(transport.requests.map(\.route), [
            "POST /api/auth/register", "GET /api/user/token", "GET /api/user", "GET /api/auth/logout",
        ])
        XCTAssertEqual(transport.requests[0].jsonBody, [
            "username": .string("u"), "password": .string("p"), "code": .string("INV"),
        ])
    }

    func testRegisterWithoutInviteOmitsCode() async throws {
        let routes = AuthFixture.exchange.merging(["POST /api/auth/register": loggedIn]) { $1 }
        let transport = AuthFixture.transport(routes)

        _ = try await AuthFixture.service(transport).register(username: "u", password: "p", inviteCode: nil)

        XCTAssertEqual(transport.requests[0].jsonBody, ["username": .string("u"), "password": .string("p")])
    }

    func testInviteCodeFromLink() {
        XCTAssertEqual(AuthService.inviteCode(from: "https://z.example.com/invite/AbC123"), "AbC123")
        XCTAssertEqual(AuthService.inviteCode(from: " https://z.example.com/invite/AbC123?x=1 "), "AbC123")
        XCTAssertEqual(AuthService.inviteCode(from: "AbC123"), "AbC123")
        XCTAssertNil(AuthService.inviteCode(from: "  "))
        XCTAssertNil(AuthService.inviteCode(from: "https://z.example.com/invite/"))
    }

    func testPastedTokenTrimmed() async throws {
        let transport = AuthFixture.transport(AuthFixture.exchange)

        let credentials = try await AuthFixture.service(transport).credentials(pastedToken: "  Bearer T\n")

        XCTAssertEqual(credentials, AuthFixture.credentials)
        XCTAssertEqual(transport.requests.map(\.route), ["GET /api/user"])
        XCTAssertEqual(transport.requests[0].header("Authorization"), "T")
    }

    func testPastedTokenInvalid() async {
        let transport = AuthFixture.transport([
            "GET /api/user": FixtureTransport.json(401, #"{"error":"Invalid token","code":2001,"statusCode":401}"#),
        ])

        await assertThrowsZipline(try await AuthFixture.service(transport).credentials(pastedToken: "bad")) {
            XCTAssertTrue($0.isUnauthorized)
        }
    }

    func testPastedTokenEmpty() async {
        let transport = AuthFixture.transport(AuthFixture.exchange)

        await assertThrowsZipline(try await AuthFixture.service(transport).credentials(pastedToken: " \n")) {
            XCTAssertTrue($0.isUnauthorized)
        }
        XCTAssertEqual(transport.requests.count, 0)
    }

    func testSessionCookieExchange() async throws {
        let transport = AuthFixture.transport(AuthFixture.exchange)

        let credentials = try await AuthFixture.service(transport).credentials(sessionCookie: "abc")

        XCTAssertEqual(credentials, AuthFixture.credentials)
        XCTAssertEqual(transport.requests.map(\.route), ["GET /api/user/token", "GET /api/user", "GET /api/auth/logout"])
        XCTAssertEqual(transport.requests[0].header("Cookie"), "zipline_session=abc")
        XCTAssertEqual(transport.requests[2].header("Cookie"), "zipline_session=abc")
    }

    // MARK: Passkey

    private let passkeyOptions = FixtureTransport.json(
        200, #"{"id":"cid","options":{"challenge":"AAEC","rpId":"zip.example.com","userVerification":"preferred"}}"#,
        headers: ["set-cookie": "webauthn-challenge-id=cid; Path=/; HttpOnly; SameSite=Lax"])
    private let passkeyChallenge = PasskeyChallenge(challenge: Data([0, 1, 2]), rpID: "zip.example.com",
                                                    allowedCredentialIDs: [], challengeCookie: "cid")
    private let passkeyAssertion = PasskeyAssertion(credentialID: Data([9]), clientDataJSON: Data([1]), authenticatorData: Data([2]),
                                                    signature: Data([3]), userHandle: Data([4]))

    func testPasskeyLoginFlow() async throws {
        let routes = AuthFixture.exchange.merging([
            "GET /api/auth/webauthn/options": passkeyOptions,
            "POST /api/auth/webauthn": loggedIn,
        ]) { $1 }
        let transport = AuthFixture.transport(routes)
        let service = AuthFixture.service(transport)

        let challenge = try await service.beginPasskeyLogin()
        XCTAssertEqual(challenge, passkeyChallenge)

        let credentials = try await service.finishPasskeyLogin(challenge, passkeyAssertion)

        XCTAssertEqual(credentials, AuthFixture.credentials)
        let requests = transport.requests
        XCTAssertEqual(requests.map(\.route), [
            "GET /api/auth/webauthn/options", "POST /api/auth/webauthn",
            "GET /api/user/token", "GET /api/user", "GET /api/auth/logout",
        ])
        XCTAssertEqual(requests[1].header("Cookie"), "webauthn-challenge-id=cid")
        XCTAssertEqual(requests[1].jsonBody, ["response": WebAuthn.assertionJSON(passkeyAssertion)])
        XCTAssertEqual(requests[2].header("Cookie"), "zipline_session=abc")
    }

    /// If the transport doesn't pass Set-Cookie through, the response's `id` field is the same value.
    func testPasskeyChallengeCookieFallsBackToID() async throws {
        let transport = AuthFixture.transport([
            "GET /api/auth/webauthn/options": FixtureTransport.json(
                200, #"{"id":"cid2","options":{"challenge":"AAEC","rpId":"zip.example.com"}}"#),
        ])

        let challenge = try await AuthFixture.service(transport).beginPasskeyLogin()

        XCTAssertEqual(challenge.challengeCookie, "cid2")
    }

    func testPasskeyExpired() async {
        let transport = AuthFixture.transport([
            "POST /api/auth/webauthn": FixtureTransport.json(
                400, #"{"error":"Passkey registration timed out, try again later","code":1048,"statusCode":400}"#),
        ])

        await assertThrowsZipline(try await AuthFixture.service(transport).finishPasskeyLogin(passkeyChallenge, passkeyAssertion)) {
            XCTAssertEqual($0.userMessage, "The passkey request expired. Try again.")
        }
        XCTAssertEqual(transport.requests.count, 1)
    }

    /// 1051: the server couldn't verify the assertion (typically the origin doesn't match).
    /// The text comes from the error table; here only the code arriving intact matters.
    func testPasskeyOriginMismatch() async {
        let transport = AuthFixture.transport([
            "POST /api/auth/webauthn": FixtureTransport.json(
                400, #"{"error":"Error verifying passkey authentication","code":1051,"statusCode":400}"#),
        ])

        await assertThrowsZipline(try await AuthFixture.service(transport).finishPasskeyLogin(passkeyChallenge, passkeyAssertion)) {
            XCTAssertEqual($0, .api(status: 400, code: 1051, message: "Error verifying passkey authentication"))
            XCTAssertFalse($0.userMessage.hasPrefix("Server error"), $0.userMessage)
        }
    }

    /// The token must not show up either when interpolated or in an XCTest failure message.
    func testCredentialsDescriptionHidesToken() {
        let credentials = Credentials(server: AuthFixture.server, token: "SECRET-TOKEN", userID: "1", username: "u", role: .user)

        XCTAssertFalse("\(credentials)".contains("SECRET-TOKEN"))
        XCTAssertFalse(String(reflecting: credentials).contains("SECRET-TOKEN"))
        XCTAssertFalse("\(LoginResult.success(credentials))".contains("SECRET-TOKEN"))
    }
}
