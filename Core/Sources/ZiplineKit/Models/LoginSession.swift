import Foundation

/// `userSessionSchema`. `current` is not a server key: `sessions()` sets it on the response's `current` element.
public struct LoginSession: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var createdAt: Date?
    public var client: String?
    public var device: String?
    public var ua: String?
    public var current: Bool?
}
