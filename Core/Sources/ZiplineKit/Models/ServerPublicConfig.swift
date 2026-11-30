/// `GET /api/server/public` (`src/server/routes/api/server/public.ts`, publicConfigSchema).
public struct ServerPublicConfig: Codable, Sendable, Hashable {
    public var oauth: OAuthFlags
    public var oauthEnabled: OAuthProviders
    public var website: Website
    public var features: Features
    public var mfa: MFA
    public var files: Files
    public var chunks: Chunks
    public var firstSetup: Bool
    public var domains: [String]?
    public var returnHttps: Bool

    public struct OAuthFlags: Codable, Sendable, Hashable {
        public var bypassLocalLogin: Bool
        public var loginOnly: Bool
    }

    public struct OAuthProviders: Codable, Sendable, Hashable {
        public var discord: Bool
        public var github: Bool
        public var google: Bool
        public var oidc: Bool
    }

    public struct Website: Codable, Sendable, Hashable {
        public var title: String?
        public var tos: Bool
    }

    public struct Features: Codable, Sendable, Hashable {
        public var oauthRegistration: Bool
        public var userRegistration: Bool
    }

    public struct MFA: Codable, Sendable, Hashable {
        public var passkeys: Bool
    }

    public struct Files: Codable, Sendable, Hashable {
        /// bytes format ("100mb").
        public var maxFileSize: String
        public var defaultFormat: String
        /// ms format ("30d"), nil = no limit.
        public var maxExpiration: String?
        public var extensionlessUrls: Bool?
    }

    public struct Chunks: Codable, Sendable, Hashable {
        /// Above this we chunk (bytes format, default "95mb").
        public var max: String
        /// Size of one chunk (default "25mb").
        public var size: String
        public var enabled: Bool
    }
}
