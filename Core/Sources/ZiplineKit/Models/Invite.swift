import Foundation

/// `inviteSchema` (`src/lib/db/models/invite.ts`). Its link: `ZiplineClient.inviteURL(code:)`.
public struct Invite: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var code: String
    public var uses: Int
    public var maxUses: Int?
    public var expiresAt: Date?
    public var createdAt: Date?
}
