import AuthenticationServices
import Foundation
import Observation
import os
import SwiftUI
import ZiplineKit
import ZiplinePlatform

/// Shared state of the sign-in flow. The password lives only in memory and is cleared right after a successful sign-in.
@MainActor @Observable final class LoginFlowModel {
    private static let lastServerKey = "lastServerAddress"

    let session: SessionManager
    var path: [LoginStep] = []
    var serverInput: String
    var username = ""
    var password = ""

    private(set) var server: URL?
    private(set) var config: ServerPublicConfig?
    private(set) var isWorking = false
    private(set) var errorMessage: String?
    /// The server is up but not set up yet: the error comes with an "Open in Browser" button.
    private(set) var needsSetup = false

    init(session: SessionManager) {
        self.session = session
        // Only the address is stored (UserDefaults), never a token or password.
        serverInput = UserDefaults.standard.string(forKey: Self.lastServerKey) ?? ""
    }

    var host: String { server?.host() ?? "" }
    var setupURL: URL? { server?.appending(path: "auth/setup") }
    var allowsLocalLogin: Bool {
        guard let config else { return true }
        return !config.oauth.loginOnly && !config.oauth.bypassLocalLogin
    }

    func clearError() {
        errorMessage = nil
        needsSetup = false
    }

    func changeServer() {
        path = []
    }

    /// On navigation change: the error disappears, and going back to the server step also clears the password from memory.
    func pathChanged() {
        clearError()
        if path.isEmpty { clearSecrets() }
    }

    func submitServer() async {
        await run { () async throws(ZiplineError) in
            var url = try ServerURL.normalize(self.serverInput)
            // Before the probe: a server that isn't set up throws, and "Open in Browser" needs this host.
            self.server = url
            let config: ServerPublicConfig
            do throws(ZiplineError) {
                config = try await ZiplineClient.probe(url, transport: URLSessionTransport.shared, clientInfo: .current)
            } catch {
                // Typed http:// but the server only answers on https (it redirects): use https from now on,
                // so the token never goes out in cleartext first.
                guard url.scheme == "http", error != .cancelled,
                      var secure = URLComponents(url: url, resolvingAgainstBaseURL: false) else { throw error }
                secure.scheme = "https"
                if secure.port == 80 { secure.port = nil }
                guard let https = secure.url,
                      let upgraded = try? await ZiplineClient.probe(https, transport: URLSessionTransport.shared, clientInfo: .current)
                else { throw error }
                url = https
                config = upgraded
            }
            self.server = url
            self.config = config
            UserDefaults.standard.set(url.absoluteString, forKey: Self.lastServerKey)
            Logger.ui.info("Server OK: \(url.host() ?? "", privacy: .public)")
            self.path = [.credentials]
        }
    }

    /// Password sign-in; `totpCode` comes in the second step.
    func login(totpCode: String? = nil) async {
        await run { () async throws(ZiplineError) in
            let result = try await self.auth().login(
                username: self.username.trimmingCharacters(in: .whitespaces),
                password: self.password,
                totpCode: totpCode
            )
            try await self.handle(result)
        }
    }

    func register(username: String, password: String, invite: String) async {
        await run { () async throws(ZiplineError) in
            let result = try await self.auth().register(
                username: username.trimmingCharacters(in: .whitespaces),
                password: password,
                inviteCode: AuthService.inviteCode(from: invite)
            )
            try await self.handle(result)
        }
    }

    func login(pastedToken: String) async {
        await run(unauthorizedMessage: "Invalid token.") { () async throws(ZiplineError) in
            try await self.finish(try await self.auth().credentials(pastedToken: pastedToken))
        }
    }

    func login(sessionCookie: String) async {
        await run { () async throws(ZiplineError) in
            try await self.finish(try await self.auth().credentials(sessionCookie: sessionCookie))
        }
    }

    /// `controller` is the calling view's `@Environment(\.authorizationController)` value.
    func loginWithPasskey(using controller: AuthorizationController) async {
        await run { () async throws(ZiplineError) in
            let auth = try self.auth()
            let challenge = try await auth.beginPasskeyLogin()
            let assertion = try await PasskeyAuthenticator.assert(challenge, using: controller)
            try await self.finish(try await auth.finishPasskeyLogin(challenge, assertion))
        }
    }

    /// The error of the OAuth page (given by `WebLoginView`).
    func fail(message: String) {
        Logger.ui.error("OAuth page error: \(message, privacy: .private)")
        needsSetup = false
        errorMessage = message
    }

    private func auth() throws(ZiplineError) -> AuthService {
        guard let server else { throw ZiplineError.invalidServerURL }
        return session.authService(for: server)
    }

    private func handle(_ result: LoginResult) async throws(ZiplineError) {
        switch result {
        case .needsTOTP:
            Logger.ui.info("Sign-in: TOTP code required")
            if path.last != .totp { path.append(.totp) }
        case .success(let credentials):
            try await finish(credentials)
        }
    }

    private func finish(_ credentials: Credentials) async throws(ZiplineError) {
        try await session.signIn(credentials)
        clearSecrets()
        Logger.ui.info("Signed in: \(credentials.username, privacy: .private) · \(credentials.server.host() ?? "", privacy: .public)")
    }

    private func clearSecrets() {
        username = ""
        password = ""
    }

    /// `caller` is only for the log (which sign-in step failed).
    private func run(unauthorizedMessage: String? = nil, caller: String = #function,
                     _ work: () async throws(ZiplineError) -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        clearError()
        do throws(ZiplineError) {
            try await work()
        } catch {
            needsSetup = error == .serverNotSetUp
            if let shown = error.logged(function: caller) {
                errorMessage = shown.isUnauthorized ? unauthorizedMessage ?? shown.userMessage : shown.userMessage
            }
        }
        isWorking = false
    }
}
