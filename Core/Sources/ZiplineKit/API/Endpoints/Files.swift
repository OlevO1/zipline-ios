import Foundation

extension ZiplineClient {
    public func files(_ query: FileQuery) async throws(ZiplineError) -> FilePage {
        try await send(HTTPRequest(.get, "/api/user/files", query: query.queryItems))
    }

    /// The PATCH response has no `password` either: if the patch set it we know from that, otherwise it stays nil (unknown).
    public func updateFile(id: String, _ patch: FilePatch) async throws(ZiplineError) -> ZiplineFile {
        var file: ZiplineFile = try await send(.json(.patch, "/api/user/files/\(id)", patch))
        switch patch.password {
        case .set?: file.password = file.password ?? true
        case .clear?: file.password = file.password ?? false
        case nil: break
        }
        return file
    }

    public func setFavorite(_ fileIDs: [String], _ favorite: Bool) async throws(ZiplineError) {
        _ = try await send(.json(.patch, "/api/user/files/transaction", FileTransaction(files: fileIDs, favorite: favorite)))
    }

    public func moveFiles(_ fileIDs: [String], toFolder folderID: String) async throws(ZiplineError) {
        _ = try await send(.json(.patch, "/api/user/files/transaction", FileTransaction(files: fileIDs, folder: folderID)))
    }

    /// `alsoFromStorage: false` deletes only from the database; the file stays in storage.
    public func deleteFiles(_ fileIDs: [String], alsoFromStorage: Bool) async throws(ZiplineError) {
        _ = try await send(.json(.delete, "/api/user/files/transaction", FileTransaction(files: fileIDs, deleteDatasourceFiles: alsoFromStorage)))
    }

    /// The file content, with auth (`urlRequest` turns it into a URLRequest). A Range header works too.
    /// A password-protected file also needs the `accessToken` (`fileAccessToken`), otherwise 3018 is returned (raw.ts).
    public func rawRequest(fileID: String, download: Bool = false, accessToken: String? = nil) -> HTTPRequest {
        var query: [URLQueryItem] = []
        if download { query.append(URLQueryItem(name: "download", value: "true")) }
        if let accessToken { query.append(URLQueryItem(name: "token", value: accessToken)) }
        return HTTPRequest(.get, "/api/user/files/\(fileID)/raw", query: query)
    }

    /// The server-generated thumbnail (videos only). The raw endpoint handles `.thumbnail…` names separately.
    public func thumbnailRequest(for file: ZiplineFile) -> HTTPRequest? {
        guard let path = file.thumbnail?.path, !path.isEmpty else { return nil }
        return HTTPRequest(.get, "/api/user/files/\(path)/raw")
    }

    /// To open a password-protected file: an access token from the password (`POST /api/user/files/:id/password`).
    public func fileAccessToken(id: String, password: String) async throws(ZiplineError) -> String {
        let response: AccessTokenResponse = try await send(.json(.post, "/api/user/files/\(id)/password", ["password": password]))
        return response.token
    }

    /// The copyable public link: the server's `url`, or `<server><filesRoute>/<name>`.
    public func publicURL(for file: ZiplineFile, routes: WebSettings?, domain: String? = nil) -> URL {
        let path = file.url ?? "\(routes?.filesRoute ?? "/u")/\(file.name)"
        return absoluteURL(path, domain: domain)
    }
}

private struct FileTransaction: Encodable, Sendable {
    var files: [String]
    var favorite: Bool?
    var folder: String?
    var deleteDatasourceFiles: Bool?

    enum CodingKeys: String, CodingKey {
        case files, favorite, folder
        case deleteDatasourceFiles = "delete_datasourceFiles"
    }
}

private struct AccessTokenResponse: Decodable, Sendable { let token: String }
