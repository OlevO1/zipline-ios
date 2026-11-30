import Foundation

/// What we keep from signing in: the server and the user's API token. Stored in the Keychain.
public struct Credentials: Codable, Sendable, Equatable {
    public var server: URL
    public var token: String
    public var userID: String
    public var username: String
    public var role: Role

    public init(server: URL, token: String, userID: String, username: String, role: Role) {
        self.server = server
        self.token = token
        self.userID = userID
        self.username = username
        self.role = role
    }
}

// The token must not end up in logs or error messages, even if someone interpolates the value.
extension Credentials: CustomStringConvertible, CustomDebugStringConvertible {
    public var description: String { "Credentials(\(username)@\(server.host ?? "?"))" }
    public var debugDescription: String { description }
}

public enum LoginResult: Sendable, Equatable {
    /// TOTP is enabled on the account: the request must be sent again with the 6-digit code.
    case needsTOTP
    case success(Credentials)
}
