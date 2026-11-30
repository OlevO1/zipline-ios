import Foundation

/// userSchema from `src/lib/db/models/user.ts`. Only id, username and role are required.
public struct User: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var username: String
    public var role: Role
    public var createdAt: Date?
    public var avatar: String?
    public var totpEnabled: Bool?
    public var quota: Quota?
    public var oauthProviders: [LinkedOAuth]?

    public init(id: String, username: String, role: Role, createdAt: Date? = nil, avatar: String? = nil,
                totpEnabled: Bool? = nil, quota: Quota? = nil, oauthProviders: [LinkedOAuth]? = nil) {
        self.id = id
        self.username = username
        self.role = role
        self.createdAt = createdAt
        self.avatar = avatar
        self.totpEnabled = totpEnabled
        self.quota = quota
        self.oauthProviders = oauthProviders
    }
}

/// `UserQuota` (schema.ts): `filesQuota` is the "BY_BYTES" / "BY_FILES" enum, `maxBytes` is text ("10gb").
public struct Quota: Codable, Sendable, Hashable {
    public var filesQuota: String?
    public var maxBytes: String?
    public var maxFiles: Int?
    public var maxUrls: Int?

    public init(filesQuota: String? = nil, maxBytes: String? = nil, maxFiles: Int? = nil, maxUrls: Int? = nil) {
        self.filesQuota = filesQuota
        self.maxBytes = maxBytes
        self.maxFiles = maxFiles
        self.maxUrls = maxUrls
    }
}
