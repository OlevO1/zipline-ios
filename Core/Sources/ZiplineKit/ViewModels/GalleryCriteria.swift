import Foundation

/// Gallery filtering, sorting and search → `FileQuery`.
public struct GalleryCriteria: Sendable, Equatable {
    public var filter: GalleryFilter = .all
    public var sort: GallerySort = .newest
    public var searchField: FileSearchField = .name
    public var searchText = ""
    /// IDs of the tags selected for "Tag" search.
    public var tagIDs: Set<String> = []

    public init() {}

    /// Display names of the search fields (for the scope bar).
    public static func title(for field: FileSearchField) -> String {
        switch field {
        case .name: "Name"
        case .originalName: "Original Name"
        case .type: "Type"
        case .tags: "Tag"
        case .id: "ID"
        }
    }

    /// Keeps the folder and page size of `query`.
    public func apply(to query: FileQuery) -> FileQuery {
        var query = query
        query.mediaOnly = filter == .media
        query.favoritesOnly = filter == .favorites

        switch sort {
        case .newest: (query.sort, query.ascending) = (.createdAt, false)
        case .oldest: (query.sort, query.ascending) = (.createdAt, true)
        case .name: (query.sort, query.ascending) = (.name, true)
        case .size: (query.sort, query.ascending) = (.size, false)        // largest first
        case .views: (query.sort, query.ascending) = (.views, false)      // most viewed first
        case .expiry: (query.sort, query.ascending) = (.deletesAt, true)  // soonest to expire first
        }

        if searchField == .tags {
            // The server expects comma-separated tag IDs; sorted so the query is stable.
            query.search = tagIDs.isEmpty ? nil : FileSearch(field: .tags, text: tagIDs.sorted().joined(separator: ","))
        } else {
            let text = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            query.search = text.isEmpty ? nil : FileSearch(field: searchField, text: text)
        }
        return query
    }
}
