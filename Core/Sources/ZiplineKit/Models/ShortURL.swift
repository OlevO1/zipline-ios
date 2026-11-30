import Foundation

/// `urlSchema` (`src/lib/db/models/url.ts`). `url` is only present in the create response.
public struct ShortURL: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var code: String
    public var destination: String
    public var vanity: String?
    public var views: Int?
    public var maxViews: Int?
    public var enabled: Bool?
    public var createdAt: Date?
    public var url: String?

    public init(id: String, code: String, destination: String, vanity: String? = nil, views: Int? = nil, maxViews: Int? = nil,
                enabled: Bool? = nil, createdAt: Date? = nil, url: String? = nil) {
        self.id = id
        self.code = code
        self.destination = destination
        self.vanity = vanity
        self.views = views
        self.maxViews = maxViews
        self.enabled = enabled
        self.createdAt = createdAt
        self.url = url
    }
}
