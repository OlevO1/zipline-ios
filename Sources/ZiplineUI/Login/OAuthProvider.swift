import Foundation
import ZiplineKit

/// Zipline's OAuth providers.
enum OAuthProvider: String, CaseIterable, Identifiable {
    case discord, github, google, oidc

    var id: String { rawValue }

    var buttonTitle: String {
        switch self {
        case .discord: "Sign In with Discord"
        case .github: "Sign In with GitHub"
        case .google: "Sign In with Google"
        case .oidc: "Sign In with OIDC"
        }
    }

    func isEnabled(in config: ServerPublicConfig) -> Bool {
        switch self {
        case .discord: config.oauthEnabled.discord
        case .github: config.oauthEnabled.github
        case .google: config.oauthEnabled.google
        case .oidc: config.oauthEnabled.oidc
        }
    }

    func startURL(server: URL) -> URL {
        server.appending(path: "api/auth/oauth/\(rawValue)")
    }
}
