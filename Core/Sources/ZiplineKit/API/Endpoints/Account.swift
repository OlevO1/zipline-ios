import Foundation

extension ZiplineClient {
    /// `GET /api/user` → `{user, token?}`.
    public func me() async throws(ZiplineError) -> User {
        let response: UserEnvelope = try await send(HTTPRequest(.get, "/api/user"))
        return response.user
    }

    public func updateMe(_ patch: UserPatch) async throws(ZiplineError) -> User {
        let response: UserEnvelope = try await send(.json(.patch, "/api/user", patch))
        return response.user
    }

    /// `data:image/…;base64,…` (raw text body), nil if there is no avatar (9002).
    public func avatarDataURL() async throws(ZiplineError) -> String? {
        let response: HTTPResponse
        do throws(ZiplineError) {
            response = try await send(HTTPRequest(.get, "/api/user/avatar"))
        } catch {
            if case .api(404, _, _) = error { return nil }
            throw error
        }
        if let quoted = try? ZiplineJSON.decoder.decode(String.self, from: response.body) { return quoted }
        let text = String(decoding: response.body, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    public func userStats() async throws(ZiplineError) -> UserStats {
        try await send(HTTPRequest(.get, "/api/user/stats"))
    }

    /// The last 14 days (the server default), per day.
    public func activity() async throws(ZiplineError) -> [ActivityDay] {
        let response: ActivityResponse = try await send(HTTPRequest(.get, "/api/user/activity"))
        return response.series
    }

    public func token() async throws(ZiplineError) -> String {
        let response: TokenResponse = try await send(HTTPRequest(.get, "/api/user/token"))
        return response.token
    }

    /// Issues a new token; the old one (and with it every other client) becomes invalid immediately.
    public func resetToken() async throws(ZiplineError) -> String {
        let response: TokenResponse = try await send(HTTPRequest(.patch, "/api/user/token"))
        return response.token
    }

    /// The current one (`current == true`) first, then the rest. When called with a token the server can't tell
    /// which session is "current" (that comes from the cookie), so then all have `current == false`.
    public func sessions() async throws(ZiplineError) -> [LoginSession] {
        let response: SessionsResponse = try await send(HTTPRequest(.get, "/api/user/sessions"))
        var current = response.current.map { [$0] } ?? []
        var other = response.other
        for index in current.indices { current[index].current = true }
        for index in other.indices { other[index].current = false }
        return current + other
    }

    public func revokeSession(id: String) async throws(ZiplineError) {
        _ = try await send(.json(.delete, "/api/user/sessions", ["sessionId": id]))
    }

    public func revokeOtherSessions() async throws(ZiplineError) {
        _ = try await send(.json(.delete, "/api/user/sessions", ["all": true]))
    }

    public func linkedOAuth() async throws(ZiplineError) -> [LinkedOAuth] {
        try await send(HTTPRequest(.get, "/api/auth/oauth"))
    }

    /// `provider`: DISCORD, GOOGLE, GITHUB or OIDC.
    public func unlinkOAuth(provider: String) async throws(ZiplineError) {
        _ = try await send(.json(.delete, "/api/auth/oauth", ["provider": provider]))
    }

    public func exports() async throws(ZiplineError) -> [UserExport] {
        try await send(HTTPRequest(.get, "/api/user/export"))
    }

    /// The server builds it in the background; `exports()` shows when it is `completed`.
    public func startExport() async throws(ZiplineError) {
        _ = try await send(HTTPRequest(.post, "/api/user/export"))
    }

    public func deleteExport(id: String) async throws(ZiplineError) {
        _ = try await send(HTTPRequest(.delete, "/api/user/export", query: [URLQueryItem(name: "id", value: id)]))
    }

    /// The finished export ZIP, with auth.
    public func exportDownloadRequest(id: String) -> HTTPRequest {
        HTTPRequest(.get, "/api/user/export", query: [URLQueryItem(name: "id", value: id)])
    }
}

/// `{user, token?}` (`GET /api/user`, `PATCH /api/user`); `AuthService` reads this too.
struct UserEnvelope: Decodable, Sendable { let user: User }

/// `{token}` (`GET/PATCH /api/user/token`); `AuthService` reads this too.
struct TokenResponse: Decodable, Sendable { let token: String }

private struct ActivityResponse: Decodable, Sendable { let series: [ActivityDay] }

private struct SessionsResponse: Decodable, Sendable {
    let current: LoginSession?
    let other: [LoginSession]
}
