/// An element of `GET /api/server/clear_zeros`: a file that is 0 bytes on disk.
public struct ZeroByteFile: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}
