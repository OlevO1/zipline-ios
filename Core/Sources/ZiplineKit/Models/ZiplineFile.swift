import Foundation

/// `fileSchema` (`src/lib/db/models/file.ts`). Required: id, name, type, size, createdAt.
public struct ZiplineFile: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    /// The name stored on the server (the link is built from it).
    public var name: String
    /// MIME type.
    public var type: String
    public var size: Int64
    public var createdAt: Date
    public var originalName: String?
    public var updatedAt: Date?
    public var deletesAt: Date?
    public var views: Int?
    public var maxViews: Int?
    public var favorite: Bool?
    /// Whether it is password-protected (the server returns a Bool, never the password).
    public var password: Bool?
    public var folderId: String?
    /// The server generates thumbnails for videos only.
    public var thumbnail: Thumbnail?
    public var tags: [Tag]?
    /// Relative ("/u/<name>") or absolute; `ZiplineClient.publicURL(for:routes:)` makes it complete.
    public var url: String?

    public init(id: String, name: String, type: String, size: Int64, createdAt: Date, originalName: String? = nil,
                updatedAt: Date? = nil, deletesAt: Date? = nil, views: Int? = nil, maxViews: Int? = nil, favorite: Bool? = nil,
                password: Bool? = nil, folderId: String? = nil, thumbnail: Thumbnail? = nil, tags: [Tag]? = nil, url: String? = nil) {
        self.id = id
        self.name = name
        self.type = type
        self.size = size
        self.createdAt = createdAt
        self.originalName = originalName
        self.updatedAt = updatedAt
        self.deletesAt = deletesAt
        self.views = views
        self.maxViews = maxViews
        self.favorite = favorite
        self.password = password
        self.folderId = folderId
        self.thumbnail = thumbnail
        self.tags = tags
        self.url = url
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        type = try c.decode(String.self, forKey: .type)
        size = try c.decodeFlexibleInt64(forKey: .size)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        originalName = try c.decodeIfPresent(String.self, forKey: .originalName)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
        deletesAt = try c.decodeIfPresent(Date.self, forKey: .deletesAt)
        views = try c.decodeIfPresent(Int.self, forKey: .views)
        maxViews = try c.decodeIfPresent(Int.self, forKey: .maxViews)
        favorite = try c.decodeIfPresent(Bool.self, forKey: .favorite)
        password = try c.decodeIfPresent(Bool.self, forKey: .password)
        folderId = try c.decodeIfPresent(String.self, forKey: .folderId)
        thumbnail = try c.decodeIfPresent(Thumbnail.self, forKey: .thumbnail)
        tags = try c.decodeIfPresent([Tag].self, forKey: .tags)
        url = try c.decodeIfPresent(String.self, forKey: .url)
    }

    public var kind: FileKind { FileKind(mimeType: type) }
}

public struct Thumbnail: Codable, Sendable, Hashable {
    public var path: String

    public init(path: String) { self.path = path }
}

public enum FileKind: Sendable {
    case image, video, audio, text, pdf, other

    init(mimeType: String) {
        let type = mimeType.lowercased()
        let major = type.split(separator: "/").first.map(String.init) ?? ""
        switch major {
        case "image": self = .image
        case "video": self = .video
        case "audio": self = .audio
        case "text": self = .text
        default:
            if type == "application/pdf" {
                self = .pdf
            } else if ["application/json", "application/xml", "application/javascript", "application/x-sh", "application/yaml"].contains(type) {
                self = .text
            } else {
                self = .other
            }
        }
    }
}
