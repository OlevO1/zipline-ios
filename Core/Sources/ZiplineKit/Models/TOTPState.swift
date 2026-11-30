/// `GET /api/user/mfa/totp`: `{enabled: true}`, or a new secret + QR code (data URL) for enabling it.
public enum TOTPState: Sendable, Equatable {
    case enabled
    case enrollment(secret: String, qrCodeDataURL: String)
}
