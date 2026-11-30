import Foundation

/// `exportSchema`. The server stores the size as text ("104857600"); here it is a byte count.
public struct UserExport: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var completed: Bool
    public var createdAt: Date?
    public var size: Int64?
    public var files: Int?

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        completed = try c.decode(Bool.self, forKey: .completed)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt)
        size = try c.decodeFlexibleInt64IfPresent(forKey: .size)
        files = try c.decodeIfPresent(Int.self, forKey: .files)
    }
}
