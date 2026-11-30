/// `GET /api/user/stats` (`src/server/routes/api/user/stats.ts`). Storage is in bytes.
public struct UserStats: Codable, Sendable, Hashable {
    public var filesUploaded: Int?
    public var favoriteFiles: Int?
    public var views: Int?
    public var avgViews: Double?
    public var storageUsed: Int64?
    public var avgStorageUsed: Double?
    public var urlsCreated: Int?
    public var urlViews: Int?
    /// MIME type → count.
    public var sortTypeCount: [String: Int]?
}
