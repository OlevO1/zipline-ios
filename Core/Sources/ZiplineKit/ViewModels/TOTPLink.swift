import Foundation

/// The `otpauth://` link with which the Passwords app (or another authenticator) adds the TOTP secret.
public enum TOTPLink {
    public static func url(username: String, secret: String, issuer: String = "Zipline") -> URL {
        var components = URLComponents()
        components.scheme = "otpauth"
        components.host = "totp"
        components.path = "/\(issuer):\(username)"
        components.queryItems = [
            URLQueryItem(name: "secret", value: secret),
            URLQueryItem(name: "issuer", value: issuer),
        ]
        guard let url = components.url else {
            preconditionFailure("A host and a path starting with / always form a valid URL.")
        }
        return url
    }
}
