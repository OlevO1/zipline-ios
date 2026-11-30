import Foundation

/// `folderSchema` (`src/lib/db/models/folder.ts`). On the server the field is `public`, the count is `_count`.
public struct Folder: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var isPublic: Bool?
    public var allowUploads: Bool?
    public var parentId: String?
    public var createdAt: Date?
    public var files: [ZiplineFile]?
    public var children: [Folder]?
    private var counts: Counts?

    /// Number of files in the folder (`_count.files`).
    public var fileCount: Int? { counts?.files }

    public init(id: String, name: String, isPublic: Bool? = nil, allowUploads: Bool? = nil, parentId: String? = nil,
                createdAt: Date? = nil, files: [ZiplineFile]? = nil, children: [Folder]? = nil, fileCount: Int? = nil) {
        self.id = id
        self.name = name
        self.isPublic = isPublic
        self.allowUploads = allowUploads
        self.parentId = parentId
        self.createdAt = createdAt
        self.files = files
        self.children = children
        self.counts = fileCount.map { Counts(files: $0) }
    }

    private struct Counts: Codable, Sendable, Hashable {
        var files: Int?
        var children: Int?
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, allowUploads, parentId, createdAt, files, children
        case isPublic = "public"
        case counts = "_count"
    }
}
