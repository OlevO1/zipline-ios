/// `tagSchema` (`src/lib/db/models/tag.ts`). `color` is "#RRGGBB" (or "#RGB").
public struct Tag: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var color: String
    private var files: [FileRef]?

    /// Number of files with this tag (from the `files` array of the list response).
    public var fileCount: Int? { files?.count }

    public init(id: String, name: String, color: String) {
        self.id = id
        self.name = name
        self.color = color
    }

    private struct FileRef: Codable, Sendable, Hashable { var id: String }
}
