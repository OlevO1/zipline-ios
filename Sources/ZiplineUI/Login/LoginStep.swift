import Foundation

/// The steps of the sign-in flow after entering the server. The root is `ServerStepView`.
enum LoginStep: Hashable {
    case credentials
    case totp
    /// Browser guide: for passkeys, or for Google (which doesn't work in a WebView).
    case browserGuide(google: Bool)
    case token
    case register
}
