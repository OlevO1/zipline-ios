import Foundation

extension ZiplineClient {
    public func tags() async throws(ZiplineError) -> [Tag] {
        try await send(HTTPRequest(.get, "/api/user/tags"))
    }

    /// `colorHex`: "#RRGGBB" or "#RGB".
    public func createTag(name: String, colorHex: String) async throws(ZiplineError) -> Tag {
        try await send(.json(.post, "/api/user/tags", TagBody(name: name, color: colorHex)))
    }

    public func updateTag(id: String, name: String?, colorHex: String?) async throws(ZiplineError) -> Tag {
        try await send(.json(.patch, "/api/user/tags/\(id)", TagBody(name: name, color: colorHex)))
    }

    public func deleteTag(id: String) async throws(ZiplineError) {
        _ = try await send(HTTPRequest(.delete, "/api/user/tags/\(id)"))
    }
}

private struct TagBody: Encodable, Sendable {
    var name: String?
    var color: String?
}
