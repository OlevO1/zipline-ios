import Foundation

// PATCH bodies: a nil field is omitted, Clearable.clear is sent as JSON null (delete).

/// `PATCH /api/user/files/:id`. `tags` are tag IDs.
public struct FilePatch: Encodable, Sendable, Hashable {
    public var favorite: Bool?
    public var maxViews: Int?
    public var password: Clearable<String>?
    public var originalName: String?
    public var name: String?
    public var tags: [String]?

    public init(favorite: Bool? = nil, maxViews: Int? = nil, password: Clearable<String>? = nil, originalName: String? = nil,
                name: String? = nil, tags: [String]? = nil) {
        self.favorite = favorite
        self.maxViews = maxViews
        self.password = password
        self.originalName = originalName
        self.name = name
        self.tags = tags
    }
}

/// `PATCH /api/user/folders/:id`.
public struct FolderPatch: Encodable, Sendable, Hashable {
    public var name: String?
    public var isPublic: Bool?
    public var allowUploads: Bool?
    public var parentId: Clearable<String>?

    public init(name: String? = nil, isPublic: Bool? = nil, allowUploads: Bool? = nil, parentId: Clearable<String>? = nil) {
        self.name = name
        self.isPublic = isPublic
        self.allowUploads = allowUploads
        self.parentId = parentId
    }
}

/// What to do with the contents when deleting a folder.
public enum FolderChildrenAction: String, Sendable {
    case root, folder, cascade, cascadeFiles = "cascade-files"
}

/// `POST /api/user/urls`: the body and the `x-zipline-*` headers are built from this.
public struct ShortURLRequest: Sendable, Hashable {
    public var destination: URL
    public var vanity: String?
    public var maxViews: Int?
    public var password: String?
    public var enabled: Bool = true
    public var domain: String?

    public init(destination: URL, vanity: String? = nil, maxViews: Int? = nil, password: String? = nil, enabled: Bool = true,
                domain: String? = nil) {
        self.destination = destination
        self.vanity = vanity
        self.maxViews = maxViews
        self.password = password
        self.enabled = enabled
        self.domain = domain
    }
}

/// `PATCH /api/user/urls/:id`.
public struct ShortURLPatch: Encodable, Sendable, Hashable {
    public var destination: String?
    public var vanity: Clearable<String>?
    public var maxViews: Clearable<Int>?
    public var password: Clearable<String>?
    public var enabled: Bool?

    public init(destination: String? = nil, vanity: Clearable<String>? = nil, maxViews: Clearable<Int>? = nil,
                password: Clearable<String>? = nil, enabled: Bool? = nil) {
        self.destination = destination
        self.vanity = vanity
        self.maxViews = maxViews
        self.password = password
        self.enabled = enabled
    }
}

public enum ShortURLSearchField: String, Sendable {
    case destination, vanity, code
}

/// `PATCH /api/user`. `avatar` is a data URL, `.clear` = delete.
public struct UserPatch: Encodable, Sendable, Hashable {
    public var username: String?
    public var password: String?
    public var currentPassword: String?
    public var avatar: Clearable<String>?

    public init(username: String? = nil, password: String? = nil, currentPassword: String? = nil, avatar: Clearable<String>? = nil) {
        self.username = username
        self.password = password
        self.currentPassword = currentPassword
        self.avatar = avatar
    }
}

/// `PATCH /api/users/:id` (admin, `users/[id]/index.ts`). `avatar` is a URL/data URL, it can't be deleted here.
/// `quota`: `{filesType: "BY_BYTES"|"BY_FILES"|"NONE", maxBytes: "10gb"|null, maxFiles: Int|null, maxUrls: Int|null}`.
public struct AdminUserPatch: Encodable, Sendable, Hashable {
    public var username: String?
    public var password: String?
    public var role: Role?
    public var avatar: String?
    public var quota: JSONValue?

    public init(username: String? = nil, password: String? = nil, role: Role? = nil, avatar: String? = nil,
                quota: JSONValue? = nil) {
        self.username = username
        self.password = password
        self.role = role
        self.avatar = avatar
        self.quota = quota
    }
}
