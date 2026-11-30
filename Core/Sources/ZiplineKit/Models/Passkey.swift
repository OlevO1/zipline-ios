import Foundation

/// An element of `GET /api/user/mfa/passkey` (without `reg`).
public struct Passkey: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var createdAt: Date?
    public var lastUsed: Date?
}
