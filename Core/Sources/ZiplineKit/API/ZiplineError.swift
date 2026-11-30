import Foundation

public enum ZiplineError: Error, Sendable, Equatable {
    /// Non-2xx response. `message` is the server's `error` field (in the form `"E<code>: …"`), "" for a non-JSON body.
    case api(status: Int, code: Int?, message: String)
    case invalidServerURL, notZipline, serverNotSetUp
    case network(String), decoding(String), cancelled
    case fileTooLarge(limit: Int64)
    /// Local file or storage error (temp file, Keychain). The text is shown to the user unchanged.
    case file(String)

    /// Codes 2000 (bad session), 2001 (bad token), 2002 (not logged in).
    /// Other 401s don't count: 2003/2004 also come with 401 (errors.ts), and a 401 without a code is from a proxy
    /// (every Zipline error has a code), so we don't delete the login because of it.
    public var isUnauthorized: Bool {
        guard case .api(_, let code?, _) = self else { return false }
        return [2000, 2001, 2002].contains(code)
    }

    /// The message shown to the user.
    public var userMessage: String {
        switch self {
        case .network: return "Can't reach the server. Check your connection."
        case .notZipline: return "This is not a Zipline v4 server."
        case .invalidServerURL: return "Invalid server address."
        case .serverNotSetUp: return "The server isn't set up yet. Finish the setup on the web."
        case .decoding: return "Couldn't read the server's response."
        case .cancelled: return "Cancelled."
        case .fileTooLarge(let limit): return "The file is too large (max. \(ByteSize.format(limit)))."
        case .file(let message): return message
        case .api(let status, let code, let message):
            // 0 = not from the server (e.g. native passkey unavailable): no "Server error" prefix.
            if status == 0, code == nil { return message.isEmpty ? "An unexpected error occurred." : message }
            if isUnauthorized { return "Your session has expired. Sign in again." }
            if status == 429 { return "Too many attempts. Wait a few seconds." }
            if let code, let text = Self.messages[code] { return text }
            let detail = Self.stripCodePrefix(message, code: code)
            return detail.isEmpty ? "Server error (\(code ?? status))" : "Server error (\(code ?? status)): \(detail)"
        }
    }

    private static let messages: [Int: String] = [
        1035: "Invalid invite code.",
        1037: "Registration is turned off.",
        1038: "This username is taken.", 1039: "This username is taken.", 1040: "This username is taken.",
        1044: "Incorrect username or password.",
        1045: "Incorrect code.",
        1046: "The passkey request expired. Try again.", 1048: "The passkey request expired. Try again.",
        // 1049/1051: the server couldn't verify; with native passkeys typically the passkey origin is not https://<rpID>.
        1049: "The server couldn't verify the passkey. In the server settings, the passkey origin must be the server's HTTPS address.",
        1050: "Passkey registration failed. Try again.",
        1051: "The server couldn't verify the passkey. In the server settings, the passkey origin must be the server's HTTPS address.",
        1052: "The passkey isn't valid for this account.",
        1054: "Two-factor authentication is turned off on the server.",
        1060: "This is an old passkey. Register it again on the web.",
        1066: "The current password is incorrect.",
        1067: "Enter your current password too.",
        1069: "Two-factor authentication is already turned on.",
        1033: "A tag with this name already exists.", 1034: "A tag with this name already exists.",
        1041: "This short name is already taken.", 1042: "This short name is already taken.",
        2003: "This OAuth provider isn't set up on the server.",
        3000: "This requires admin permission.", 3015: "This requires admin permission.",
        3004: "Password protected.",
        3005: "Incorrect password.",
        3012: "You've reached your link quota.",
        3016: "OAuth registration is turned off.",
        3017: "OAuth sign-in isn't allowed for this account.",
        // The content of a password-protected file is served, even to the owner, only with an access token obtained from the password (raw.ts).
        3018: "The file is password protected. Enter its password.",
        4000: "Not found. It may have been deleted.",
        4001: "Not found. It may have been deleted.",
        4002: "Not found. It may have been deleted.",
        5001: "The file is too large.",
        5002: "You've reached your storage quota.",
    ]

    /// "E1028: No files were updated." → "No files were updated."
    private static func stripCodePrefix(_ message: String, code: Int?) -> String {
        guard let code, message.hasPrefix("E\(code): ") else { return message }
        return String(message.dropFirst("E\(code): ".count))
    }
}
