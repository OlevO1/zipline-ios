import os

/// Zipline's log categories (`xyz.olevo.zipline`). Tokens, passwords, cookies, TOTP codes and file contents are never
/// logged; usernames and file names only with `privacy: .private`. Nor is the URL query (it may hold a file's access token).
extension Logger {
    private static let ziplineSubsystem = "xyz.olevo.zipline"

    public static let network = Logger(subsystem: ziplineSubsystem, category: "network")
    public static let auth = Logger(subsystem: ziplineSubsystem, category: "auth")
    public static let upload = Logger(subsystem: ziplineSubsystem, category: "upload")
    public static let share = Logger(subsystem: ziplineSubsystem, category: "share")
}
