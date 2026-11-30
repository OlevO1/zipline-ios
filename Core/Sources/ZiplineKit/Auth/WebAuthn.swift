import Foundation

/// The server's passkey sign-in request (`GET /api/auth/webauthn/options`).
public struct PasskeyChallenge: Sendable, Equatable {
    public let challenge: Data
    public let rpID: String
    public let allowedCredentialIDs: [Data]
    /// The value of the `webauthn-challenge-id` cookie, sent back with the response.
    public let challengeCookie: String

    public init(challenge: Data, rpID: String, allowedCredentialIDs: [Data], challengeCookie: String) {
        self.challenge = challenge
        self.rpID = rpID
        self.allowedCredentialIDs = allowedCredentialIDs
        self.challengeCookie = challengeCookie
    }
}

/// What the device returns for a sign-in request (`ASAuthorizationPlatformPublicKeyCredentialAssertion`).
public struct PasskeyAssertion: Sendable, Equatable {
    public let credentialID: Data
    public let clientDataJSON: Data
    public let authenticatorData: Data
    public let signature: Data
    public let userHandle: Data?

    public init(credentialID: Data, clientDataJSON: Data, authenticatorData: Data, signature: Data, userHandle: Data?) {
        self.credentialID = credentialID
        self.clientDataJSON = clientDataJSON
        self.authenticatorData = authenticatorData
        self.signature = signature
        self.userHandle = userHandle
    }
}

/// The server's passkey registration request (`GET /api/user/mfa/passkey/options`).
public struct PasskeyCreationOptions: Sendable, Equatable {
    public let challenge: Data
    public let rpID: String
    public let userID: Data
    public let userName: String
    public let excludeCredentialIDs: [Data]

    /// From simplewebauthn's `PublicKeyCredentialCreationOptionsJSON` (`user.id` is base64url too).
    public init(json: JSONValue) throws(ZiplineError) {
        guard let challenge = bytes(json["challenge"]), let rpID = text(json["rp"]?["id"]),
              let userID = bytes(json["user"]?["id"]), let userName = text(json["user"]?["name"]) else {
            throw .decoding("WebAuthn creation options: missing challenge, rp.id or user")
        }
        self.challenge = challenge
        self.rpID = rpID
        self.userID = userID
        self.userName = userName
        self.excludeCredentialIDs = credentialIDs(json["excludeCredentials"])
    }
}

/// What the device returns for a registration request (`ASAuthorizationPlatformPublicKeyCredentialRegistration`).
public struct PasskeyRegistration: Sendable, Equatable {
    public let credentialID: Data
    public let clientDataJSON: Data
    public let attestationObject: Data

    public init(credentialID: Data, clientDataJSON: Data, attestationObject: Data) {
        self.credentialID = credentialID
        self.clientDataJSON = clientDataJSON
        self.attestationObject = attestationObject
    }
}

/// simplewebauthn's JSON shapes. All byte strings are unpadded base64url (RFC 4648 §5).
public enum WebAuthn {
    public static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public static func base64URLDecode(_ string: String) -> Data? {
        var base64 = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        // 4k+1 characters can't be valid base64; the other lengths get padding added.
        guard base64.count % 4 != 1 else { return nil }
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        return Data(base64Encoded: base64)
    }

    /// Response of `GET /api/auth/webauthn/options`: `{id, options: PublicKeyCredentialRequestOptionsJSON}`.
    public static func challenge(fromOptionsResponse json: JSONValue, cookie: String) throws(ZiplineError) -> PasskeyChallenge {
        let options = json["options"]
        guard let challenge = bytes(options?["challenge"]), let rpID = text(options?["rpId"]) else {
            throw .decoding("WebAuthn options: missing challenge or rpId")
        }
        return PasskeyChallenge(challenge: challenge, rpID: rpID,
                                allowedCredentialIDs: credentialIDs(options?["allowCredentials"]), challengeCookie: cookie)
    }

    /// `AuthenticationResponseJSON` for the `response` field of `POST /api/auth/webauthn`.
    public static func assertionJSON(_ assertion: PasskeyAssertion) -> JSONValue {
        var response: [String: JSONValue] = [
            "clientDataJSON": encoded(assertion.clientDataJSON),
            "authenticatorData": encoded(assertion.authenticatorData),
            "signature": encoded(assertion.signature),
        ]
        if let userHandle = assertion.userHandle { response["userHandle"] = encoded(userHandle) }
        return credentialJSON(id: assertion.credentialID, response: response)
    }

    /// `RegistrationResponseJSON` for the `response` field of `POST /api/user/mfa/passkey`.
    public static func registrationJSON(_ registration: PasskeyRegistration) -> JSONValue {
        credentialJSON(id: registration.credentialID, response: [
            "clientDataJSON": encoded(registration.clientDataJSON),
            "attestationObject": encoded(registration.attestationObject),
            // An iOS platform passkey always supports these two; the API doesn't report them separately.
            "transports": .array([.string("internal"), .string("hybrid")]),
        ])
    }

    private static func credentialJSON(id: Data, response: [String: JSONValue]) -> JSONValue {
        .object([
            "id": encoded(id),
            "rawId": encoded(id),
            "type": .string("public-key"),
            "response": .object(response),
            "clientExtensionResults": .object([:]),
            "authenticatorAttachment": .string("platform"),
        ])
    }

    private static func encoded(_ data: Data) -> JSONValue { .string(base64URLEncode(data)) }
}

private func text(_ value: JSONValue?) -> String? {
    if case .string(let string)? = value { return string }
    return nil
}

private func bytes(_ value: JSONValue?) -> Data? {
    text(value).flatMap(WebAuthn.base64URLDecode)
}

/// `[{id: base64url, type, transports?}]` → the IDs; invalid elements are skipped.
private func credentialIDs(_ value: JSONValue?) -> [Data] {
    guard case .array(let descriptors)? = value else { return [] }
    return descriptors.compactMap { bytes($0["id"]) }
}
