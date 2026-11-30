import Foundation

extension ZiplineClient {
    public func users() async throws(ZiplineError) -> [User] {
        try await send(HTTPRequest(.get, "/api/users"))
    }

    public func createUser(username: String, password: String, role: Role) async throws(ZiplineError) -> User {
        try await send(.json(.post, "/api/users", NewUser(username: username, password: password, role: role)))
    }

    public func updateUser(id: String, _ patch: AdminUserPatch) async throws(ZiplineError) -> User {
        try await send(.json(.patch, "/api/users/\(id)", patch))
    }

    /// `deleteFiles`: also deletes the user's files and links (`{delete: true}`).
    public func deleteUser(id: String, deleteFiles: Bool) async throws(ZiplineError) {
        _ = try await send(.json(.delete, "/api/users/\(id)", ["delete": deleteFiles]))
    }

    public func invites() async throws(ZiplineError) -> [Invite] {
        try await send(HTTPRequest(.get, "/api/auth/invites"))
    }

    /// `expiresAt`: "never", ms format ("7d") or "date=<ISO>".
    public func createInvite(expiresAt: String, maxUses: Int?) async throws(ZiplineError) -> Invite {
        try await send(.json(.post, "/api/auth/invites", NewInvite(expiresAt: expiresAt, maxUses: maxUses)))
    }

    public func deleteInvite(id: String) async throws(ZiplineError) {
        _ = try await send(HTTPRequest(.delete, "/api/auth/invites/\(id)"))
    }

    public func inviteURL(code: String) -> URL {
        absoluteURL("/invite/\(code)")
    }

    /// The `settings` object of the response (flat keys, e.g. `coreReturnHttpsUrls`).
    public func serverSettings() async throws(ZiplineError) -> JSONValue {
        let response: SettingsResponse = try await send(HTTPRequest(.get, "/api/server/settings"))
        return response.settings
    }

    /// Only the changed keys (`SettingsDiff.changes`); returns the updated `settings`.
    public func updateServerSettings(_ changes: [String: JSONValue]) async throws(ZiplineError) -> JSONValue {
        let response: SettingsResponse = try await send(.json(.patch, "/api/server/settings", changes))
        return response.settings
    }

    public func serverStats(from: Date?, to: Date?, all: Bool) async throws(ZiplineError) -> JSONValue {
        var query: [URLQueryItem] = []
        if let from { query.append(URLQueryItem(name: "from", value: from.formatted(.iso8601))) }
        if let to { query.append(URLQueryItem(name: "to", value: to.formatted(.iso8601))) }
        query.append(URLQueryItem(name: "all", value: all ? "true" : "false"))
        return try await send(HTTPRequest(.get, "/api/stats", query: query))
    }

    /// `{datasource, storage}` (disk usage).
    public func serverStatus() async throws(ZiplineError) -> JSONValue {
        try await send(HTTPRequest(.get, "/api/server/status"))
    }

    public func clearTempFiles() async throws(ZiplineError) {
        _ = try await send(HTTPRequest(.delete, "/api/server/clear_temp"))
    }

    /// Files that are 0 bytes on disk (only id and name).
    public func zeroByteFiles() async throws(ZiplineError) -> [ZeroByteFile] {
        let response: ZeroByteResponse = try await send(HTTPRequest(.get, "/api/server/clear_zeros"))
        return response.files
    }

    public func deleteZeroByteFiles() async throws(ZiplineError) {
        _ = try await send(HTTPRequest(.delete, "/api/server/clear_zeros"))
    }

    /// Re-reads the size of stored files (doesn't delete missing ones, doesn't forcibly overwrite existing values).
    public func requerySizes() async throws(ZiplineError) {
        _ = try await send(.json(.post, "/api/server/requery_size", ["forceDelete": false, "forceUpdate": false]))
    }

    public func generateThumbnails(rerun: Bool) async throws(ZiplineError) {
        _ = try await send(.json(.post, "/api/server/thumbnails", ["rerun": rerun]))
    }
}

private struct NewUser: Encodable, Sendable {
    let username: String
    let password: String
    let role: Role
}

private struct NewInvite: Encodable, Sendable {
    let expiresAt: String
    let maxUses: Int?
}

private struct SettingsResponse: Decodable, Sendable { let settings: JSONValue }

private struct ZeroByteResponse: Decodable, Sendable { let files: [ZeroByteFile] }
