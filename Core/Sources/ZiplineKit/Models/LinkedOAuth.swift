/// A linked OAuth account (`oauthProviderSchema`, without tokens). `provider`: DISCORD, GOOGLE, GITHUB, OIDC.
public struct LinkedOAuth: Codable, Sendable, Hashable, Identifiable {
    public var provider: String
    public var username: String?

    public var id: String { provider }

    public init(provider: String, username: String? = nil) {
        self.provider = provider
        self.username = username
    }
}
