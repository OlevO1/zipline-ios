import Foundation

extension ZiplineClient {
    /// `{enabled: true}` or `{secret, qrcode}` (`user/mfa/totp.ts`). 1054 if it is disabled on the server.
    public func totpState() async throws(ZiplineError) -> TOTPState {
        let response: TOTPResponse = try await send(HTTPRequest(.get, "/api/user/mfa/totp"))
        if response.enabled == true { return .enabled }
        guard let secret = response.secret, let qrcode = response.qrcode else {
            throw .decoding("TOTP: neither `enabled` nor `secret`/`qrcode`")
        }
        return .enrollment(secret: secret, qrCodeDataURL: qrcode)
    }

    public func enableTOTP(secret: String, code: String) async throws(ZiplineError) {
        _ = try await send(.json(.post, "/api/user/mfa/totp", ["code": code, "secret": secret]))
    }

    public func disableTOTP(code: String) async throws(ZiplineError) {
        _ = try await send(.json(.delete, "/api/user/mfa/totp", ["code": code]))
    }

    /// 404 if passkeys are disabled on the server (`mfa.passkeys == false`): don't call it then.
    public func passkeys() async throws(ZiplineError) -> [Passkey] {
        try await send(HTTPRequest(.get, "/api/user/mfa/passkey"))
    }

    public func deletePasskey(id: String) async throws(ZiplineError) {
        _ = try await send(.json(.delete, "/api/user/mfa/passkey", ["id": id]))
    }

    /// `PublicKeyCredentialCreationOptionsJSON` (read by `PasskeyCreationOptions(json:)`).
    public func passkeyRegistrationOptions() async throws(ZiplineError) -> JSONValue {
        try await send(HTTPRequest(.get, "/api/user/mfa/passkey/options"))
    }

    /// `response` is the output of `WebAuthn.registrationJSON`.
    public func registerPasskey(name: String, response: JSONValue) async throws(ZiplineError) {
        _ = try await send(.json(.post, "/api/user/mfa/passkey", PasskeyRegistrationBody(response: response, name: name)))
    }
}

private struct TOTPResponse: Decodable, Sendable {
    let enabled: Bool?
    let secret: String?
    let qrcode: String?
}

private struct PasskeyRegistrationBody: Encodable, Sendable {
    let response: JSONValue
    let name: String
}
