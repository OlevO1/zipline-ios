import ZiplineKit

/// All destinations of the Settings tab (a single `navigationDestination` in `SettingsRootView`).
enum SettingsRoute: Hashable {
    case profile, password, stats, tags, uploadDefaults, security, exports, admin, server, diagnostics
    case passkeys, sessions, linkedAccounts, apiToken
    case users, user(User), invites, serverStats, maintenance, serverSettings
}
