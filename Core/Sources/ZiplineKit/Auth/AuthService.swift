import Foundation

/// Zipline's sign-in flows. Each one ends in a `Credentials`: server + API token.
///
/// The password and TOTP code live only for the duration of the call: parameters, never stored or logged.
public struct AuthService: Sendable {
    public init(server: URL, transport: any HTTPTransport, clientInfo: ClientInfo) {
        self.server = server
        self.transport = transport
        self.clientInfo = clientInfo
    }

    private let server: URL
    private let transport: any HTTPTransport
    private let clientInfo: ClientInfo

    static let sessionCookie = "zipline_session"
    static let challengeCookie = "webauthn-challenge-id"

    // MARK: Password, TOTP, registration

    public func login(username: String, password: String, totpCode: String?) async throws(ZiplineError) -> LoginResult {
        var body = ["username": username, "password": password]
        if let totpCode, !totpCode.isEmpty { body["code"] = totpCode }
        return try await authenticate("/api/auth/login", body)
    }

    public func register(username: String, password: String, inviteCode: String?) async throws(ZiplineError) -> LoginResult {
        var body = ["username": username, "password": password]
        if let code = inviteCode.flatMap(Self.inviteCode(from:)) { body["code"] = code }
        return try await authenticate("/api/auth/register", body)
    }

    /// An invite code, or the full `<server>/invite/<code>` link.
    public static func inviteCode(from input: String) -> String? {
        var code = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let marker = code.range(of: "/invite/") { code = String(code[marker.upperBound...]) }
        code = String(code.prefix { !"/?#".contains($0) })
        return code.isEmpty ? nil : code
    }

    // MARK: Passkey

    public func beginPasskeyLogin() async throws(ZiplineError) -> PasskeyChallenge {
        let response = try await anonymous.send(HTTPRequest(.get, "/api/auth/webauthn/options"))
        let json: JSONValue
        do {
            json = try ZiplineJSON.decoder.decode(JSONValue.self, from: response.body)
        } catch {
            throw .decoding("WebAuthn options: \(error)")
        }
        // The server puts the same identifier in the cookie as in the response's `id` field.
        guard let cookie = SetCookie.value(named: Self.challengeCookie, in: response, url: server) ?? json["id"].flatMap(Self.string) else {
            throw .decoding("WebAuthn options: missing challenge ID")
        }
        return try WebAuthn.challenge(fromOptionsResponse: json, cookie: cookie)
    }

    public func finishPasskeyLogin(_ challenge: PasskeyChallenge, _ assertion: PasskeyAssertion) async throws(ZiplineError) -> Credentials {
        let request = try HTTPRequest.json(
            .post, "/api/auth/webauthn", ["response": WebAuthn.assertionJSON(assertion)],
            headers: ["Cookie": "\(Self.challengeCookie)=\(challenge.challengeCookie)"])
        return try await exchangeSession(from: try await anonymous.send(request))
    }

    // MARK: Session → token

    /// OAuth: the `zipline_session` cookie captured from the WKWebView → token.
    public func credentials(sessionCookie: String) async throws(ZiplineError) -> Credentials {
        let cookie = ["Cookie": "\(Self.sessionCookie)=\(sessionCookie)"]
        let result: Result<Credentials, ZiplineError>
        do {
            let token = try await anonymous.send(HTTPRequest(.get, "/api/user/token", headers: cookie), as: TokenResponse.self).token
            result = .success(try await credentials(token: token))
        } catch {
            result = .failure(error)
        }
        // Close the temporary session. If that fails it expires on its own after 14 days; the token is independent of it.
        _ = try? await anonymous.send(HTTPRequest(.get, "/api/auth/logout", headers: cookie))
        return try result.get()
    }

    /// A token pasted from the web UI's "Copy token".
    public func credentials(pastedToken: String) async throws(ZiplineError) -> Credentials {
        var token = pastedToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if token.lowercased().hasPrefix("bearer ") {
            token = token.dropFirst(7).trimmingCharacters(in: .whitespaces)
        }
        guard !token.isEmpty else { throw .api(status: 401, code: 2001, message: "Invalid token") }
        return try await credentials(token: token)
    }

    // MARK: Internal

    private struct TOTPFlag: Decodable { let totp: Bool? }

    private static func string(_ value: JSONValue) -> String? {
        if case .string(let string) = value { return string }
        return nil
    }

    private var anonymous: ZiplineClient {
        ZiplineClient(server: server, token: nil, transport: transport, clientInfo: clientInfo)
    }

    private func authenticate(_ path: String, _ body: [String: String]) async throws(ZiplineError) -> LoginResult {
        let response = try await anonymous.send(.json(.post, path, body))
        if (try? ZiplineJSON.decoder.decode(TOTPFlag.self, from: response.body))?.totp == true { return .needsTOTP }
        return .success(try await exchangeSession(from: response))
    }

    /// Takes the session cookie from a successful sign-in response and exchanges it for a token.
    func exchangeSession(from response: HTTPResponse) async throws(ZiplineError) -> Credentials {
        guard let cookie = SetCookie.value(named: Self.sessionCookie, in: response, url: server) else {
            throw .decoding("The server didn't return a session cookie.")
        }
        return try await credentials(sessionCookie: cookie)
    }

    private func credentials(token: String) async throws(ZiplineError) -> Credentials {
        let client = ZiplineClient(server: server, token: token, transport: transport, clientInfo: clientInfo)
        let user = try await client.send(HTTPRequest(.get, "/api/user"), as: UserEnvelope.self).user
        return Credentials(server: server, token: token, userID: user.id, username: user.username, role: user.role)
    }
}
