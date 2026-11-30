import Foundation
import Observation

/// Storage for the login data. The Keychain in the app (`CredentialStore`), memory in tests.
public protocol CredentialPersisting: Sendable {
    func load() -> Credentials?
    func save(_ credentials: Credentials) throws(ZiplineError)
    func delete()
}

/// Session state: who is signed in, and which client talks to the server.
@MainActor @Observable public final class SessionManager {
    public static let expiredMessage = ZiplineError.api(status: 401, code: 2001, message: "").userMessage

    public init(store: any CredentialPersisting, transport: any HTTPTransport, clientInfo: ClientInfo,
                onSignOut: @escaping @MainActor () -> Void = {}) {
        self.store = store
        self.transport = transport
        self.clientInfo = clientInfo
        self.onSignOut = onSignOut
    }

    private let store: any CredentialPersisting
    private let transport: any HTTPTransport
    private let clientInfo: ClientInfo
    private let onSignOut: @MainActor () -> Void

    public private(set) var credentials: Credentials?
    public private(set) var client: ZiplineClient?
    public private(set) var serverConfig: ServerPublicConfig?
    public private(set) var signOutMessage: String?

    /// Incremented on every client swap, so a late 401 from an old client doesn't sign out the new one.
    @ObservationIgnored private var generation = 0

    /// At launch: store → client → server config. Stays signed in without a network too.
    public func restore() async {
        guard restoreCredentials() else { return }
        await loadServerConfig()
    }

    /// The synchronous part of `restore()`: stored login → client, without waiting for the server config
    /// (so the share extension doesn't wait for the config request). True if it signed in just now.
    @discardableResult
    public func restoreCredentials() -> Bool {
        guard credentials == nil else { return false }
        guard let saved = store.load() else {
            // Signed out elsewhere (the share extension shares the stored login): purge what this process kept.
            onSignOut()
            return false
        }
        adopt(saved)
        return true
    }

    /// Signs in only if the store actually saved it: otherwise the login would be lost on the next launch.
    public func signIn(_ credentials: Credentials) async throws(ZiplineError) {
        try store.save(credentials)
        signOutMessage = nil
        serverConfig = nil
        adopt(credentials)
        await loadServerConfig()
    }

    /// A local operation only: the token stays valid on the server.
    /// Does nothing if not signed in (or `restore()` hasn't run yet).
    public func signOut(message: String? = nil) {
        guard credentials != nil else { return }
        store.delete()
        generation += 1
        credentials = nil
        client = nil
        serverConfig = nil
        signOutMessage = message
        onSignOut()
    }

    /// After a token reset: the new token goes into a new client and into the store; the user stays signed in.
    /// The old token is already invalid on the server, so even if saving fails the new one stays in use (the error is thrown).
    public func replaceToken(_ token: String) throws(ZiplineError) {
        guard var updated = credentials else { return }
        updated.token = token
        adopt(updated)
        try store.save(updated)
    }

    /// After a username change: the stored login carries the new name too (share subtitle, TOTP link). The client stays.
    public func updateUsername(_ username: String) throws(ZiplineError) {
        guard var updated = credentials, updated.username != username else { return }
        updated.username = username
        try store.save(updated)
        credentials = updated
    }

    /// If launch was offline, the server config (chunking, size and expiry limits) stayed nil: this fills it in.
    public func reloadServerConfig() async {
        await loadServerConfig()
    }

    public func authService(for server: URL) -> AuthService {
        AuthService(server: server, transport: transport, clientInfo: clientInfo)
    }

    private func adopt(_ credentials: Credentials) {
        generation += 1
        let generation = generation
        self.credentials = credentials
        // The hook runs on the request's thread; sign-out happens on the MainActor, once per session.
        client = ZiplineClient(server: credentials.server, token: credentials.token, transport: transport,
                               clientInfo: clientInfo) { [weak self] in
            Task { @MainActor in self?.expire(generation) }
        }
    }

    private func expire(_ generation: Int) {
        guard generation == self.generation else { return }
        signOut(message: Self.expiredMessage)
    }

    private func loadServerConfig() async {
        guard let client else { return }
        let config = try? await client.serverPublic()
        // While we were waiting for the response, the user may have signed out or changed the token.
        if client === self.client || self.client?.server == client.server { serverConfig = config ?? serverConfig }
    }
}
