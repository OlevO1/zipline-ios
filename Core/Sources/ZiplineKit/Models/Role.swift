public enum Role: String, Codable, Sendable {
    case user = "USER", admin = "ADMIN", superadmin = "SUPERADMIN"

    public var isAdmin: Bool { self != .user }
}
