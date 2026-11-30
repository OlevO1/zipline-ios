import AuthenticationServices
import os
import SwiftUI
import ZiplineKit

/// Native passkey. Works only if the app's signature has the
/// `webcredentials:<rpID>` associated domain and the server serves the apple-app-site-association file.
public enum PasskeyAuthenticator {
    /// Result of the S3 spike. False while passkeys are turned off on the server
    /// and the cert isn't verified; until then the UI offers the browser route. Set by hand after the spike.
    public static let isAvailable = false

    /// `controller` is the calling view's `@Environment(\.authorizationController)` value: it provides the presentation
    /// anchor, so the extension doesn't need `UIApplication.shared` either.
    @MainActor public static func assert(_ challenge: PasskeyChallenge,
                                         using controller: AuthorizationController) async throws(ZiplineError) -> PasskeyAssertion {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: challenge.rpID)
        let request = provider.createCredentialAssertionRequest(challenge: challenge.challenge)
        if !challenge.allowedCredentialIDs.isEmpty {
            request.allowedCredentials = challenge.allowedCredentialIDs.map {
                ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
            }
        }
        guard case .passkeyAssertion(let credential) = try await perform(request, controller),
              let authenticatorData = credential.rawAuthenticatorData, let signature = credential.signature else {
            throw unavailable
        }
        return PasskeyAssertion(credentialID: credential.credentialID, clientDataJSON: credential.rawClientDataJSON,
                                authenticatorData: authenticatorData, signature: signature, userHandle: credential.userID)
    }

    @MainActor public static func register(_ options: PasskeyCreationOptions,
                                           using controller: AuthorizationController) async throws(ZiplineError) -> PasskeyRegistration {
        let provider = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: options.rpID)
        let request = provider.createCredentialRegistrationRequest(challenge: options.challenge, name: options.userName,
                                                                   userID: options.userID)
        if !options.excludeCredentialIDs.isEmpty {
            request.excludedCredentials = options.excludeCredentialIDs.map {
                ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0)
            }
        }
        guard case .passkeyRegistration(let credential) = try await perform(request, controller),
              let attestation = credential.rawAttestationObject else {
            throw unavailable
        }
        return PasskeyRegistration(credentialID: credential.credentialID, clientDataJSON: credential.rawClientDataJSON,
                                   attestationObject: attestation)
    }

    private static let unavailable = ZiplineError.api(
        status: 0, code: nil, message: "Native passkey isn't available for this server. Use browser sign-in.")

    @MainActor private static func perform(_ request: ASAuthorizationRequest,
                                           _ controller: AuthorizationController) async throws(ZiplineError) -> ASAuthorizationResult {
        do {
            let result = try await controller.performRequest(request)
            Logger.auth.info("native passkey: done")
            return result
        } catch let error as ASAuthorizationError where error.code == .canceled {
            Logger.auth.info("native passkey: cancelled by the user")
            throw .cancelled
        } catch {
            // Typically: "Application … is not associated with domain …" (no associated domain).
            let nsError = error as NSError
            Logger.auth.error("native passkey unavailable: \(nsError.domain, privacy: .public) \(nsError.code)")
            throw unavailable
        }
    }
}
