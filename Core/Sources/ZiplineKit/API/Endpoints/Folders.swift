import Foundation

extension ZiplineClient {
    public func folders(parentID: String? = nil, rootOnly: Bool = false, includeFiles: Bool = false) async throws(ZiplineError) -> [Folder] {
        var query: [URLQueryItem] = []
        if let parentID { query.append(URLQueryItem(name: "parentId", value: parentID)) }
        if rootOnly { query.append(URLQueryItem(name: "root", value: "true")) }
        if !includeFiles { query.append(URLQueryItem(name: "noincl", value: "true")) }
        return try await send(HTTPRequest(.get, "/api/user/folders", query: query))
    }

    public func createFolder(name: String, isPublic: Bool, parentID: String?) async throws(ZiplineError) -> Folder {
        try await send(.json(.post, "/api/user/folders", NewFolder(name: name, isPublic: isPublic, parentId: parentID)))
    }

    public func updateFolder(id: String, _ patch: FolderPatch) async throws(ZiplineError) -> Folder {
        try await send(.json(.patch, "/api/user/folders/\(id)", patch))
    }

    /// `children`: what to do with the contents; with `.folder` they move into the `targetFolderID` folder.
    public func deleteFolder(id: String, children: FolderChildrenAction, targetFolderID: String?) async throws(ZiplineError) {
        let body = FolderDelete(delete: "folder", childrenAction: children.rawValue, targetFolderId: targetFolderID)
        _ = try await send(.json(.delete, "/api/user/folders/\(id)", body))
    }

    public func removeFile(_ fileID: String, fromFolder folderID: String) async throws(ZiplineError) {
        _ = try await send(.json(.delete, "/api/user/folders/\(folderID)", FolderDelete(delete: "file", id: fileID)))
    }

    /// ZIP download, with auth.
    public func folderExportRequest(id: String) -> HTTPRequest {
        HTTPRequest(.get, "/api/user/folders/\(id)/export")
    }

    /// The web folder page (`/folder/:id`, only if the folder is public).
    public func publicFolderURL(id: String) -> URL {
        absoluteURL("/folder/\(id)")
    }
}

private struct NewFolder: Encodable, Sendable {
    var name: String
    var isPublic: Bool
    var parentId: String?
}

private struct FolderDelete: Encodable, Sendable {
    var delete: String
    var id: String?
    var childrenAction: String?
    var targetFolderId: String?
}
