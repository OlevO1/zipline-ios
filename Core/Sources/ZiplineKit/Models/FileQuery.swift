import Foundation

/// Parameters of `GET /api/user/files` (`paginationQs`, `src/lib/validation.ts`).
public struct FileQuery: Sendable, Hashable {
    public var page = 1, perPage = 50
    /// true → filter=dashboard (image, video, audio, text), false → filter=none. "all" is never sent.
    public var mediaOnly = false
    public var favoritesOnly = false
    public var sort: FileSort = .createdAt
    public var ascending = false
    public var search: FileSearch? = nil
    public var folderID: String? = nil

    public init() {}

    public var queryItems: [URLQueryItem] {
        var items = [URLQueryItem(name: "page", value: String(max(page, 1))),
                     URLQueryItem(name: "perpage", value: String(min(max(perPage, 1), 100))),
                     URLQueryItem(name: "filter", value: mediaOnly ? "dashboard" : "none")]
        if favoritesOnly { items.append(URLQueryItem(name: "favorite", value: "true")) }
        items.append(URLQueryItem(name: "sortBy", value: sort.rawValue))
        items.append(URLQueryItem(name: "order", value: ascending ? "asc" : "desc"))
        if let search {
            let text = search.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                items.append(URLQueryItem(name: "searchField", value: search.field.rawValue))
                items.append(URLQueryItem(name: "searchQuery", value: text))
            }
        }
        if let folderID { items.append(URLQueryItem(name: "folder", value: folderID)) }
        return items
    }
}

public enum FileSort: String, CaseIterable, Sendable {
    case createdAt, updatedAt, name, originalName, size, type, views, deletesAt
}

public struct FileSearch: Sendable, Hashable {
    public var field: FileSearchField
    /// For `.tags`, comma-separated tag IDs.
    public var text: String

    public init(field: FileSearchField, text: String) {
        self.field = field
        self.text = text
    }
}

public enum FileSearchField: String, CaseIterable, Sendable {
    case name, originalName, type, tags, id
}
