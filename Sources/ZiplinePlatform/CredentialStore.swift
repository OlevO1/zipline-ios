import Foundation
import os
import ZiplineKit

/// How the app and the share extension see the same sign-in (keychain sharing spike, S2).
public enum CredentialSharingMode: String, Sendable {
    /// K1: no group; works if signing gives both of them the same default group.
    case defaultGroup
    /// K2: `<TEAMID>.xyz.olevo.zipline.shared`.
    case explicitGroup
    /// K3: `group.xyz.olevo.zipline` (needs an App Group entitlement).
    case appGroup
    /// No sharing: the extension signs in to its own keychain.
    case local
}

/// The sign-in and the upload defaults in the Keychain, so the extension sees them too.
public struct CredentialStore: CredentialPersisting {
    /// Result of the S2 spike: K1 → `.defaultGroup`, K2 → `.explicitGroup`,
    /// K3 → `.appGroup`, none of them → `.local`. Set by hand after the spike.
    public static let sharingMode: CredentialSharingMode = .defaultGroup

    public static let shared = CredentialStore(mode: sharingMode)

    public let mode: CredentialSharingMode

    public init(mode: CredentialSharingMode) {
        self.mode = mode
    }

    private static let credentialsAccount = "credentials"
    private static let uploadDefaultsAccount = "upload-defaults"

    private var keychain: KeychainStore { KeychainStore(mode: mode) }

    public func load() -> Credentials? {
        keychain.read(Self.credentialsAccount).flatMap { try? JSONDecoder().decode(Credentials.self, from: $0) }
    }

    public func save(_ credentials: Credentials) throws(ZiplineError) {
        guard let data = try? JSONEncoder().encode(credentials) else {
            throw .file("Couldn't save your sign-in details.")
        }
        try keychain.write(data, account: Self.credentialsAccount)
        Logger.auth.info("sign-in saved (\(mode.rawValue, privacy: .public)): \(credentials.username, privacy: .private)")
    }

    /// Sign-out: the account-bound defaults (folder, password) are deleted too.
    public func delete() {
        keychain.delete(Self.credentialsAccount)
        keychain.delete(Self.uploadDefaultsAccount)
        Logger.auth.info("sign-in deleted from the Keychain")
    }

    public func uploadDefaults() -> UploadOptions {
        keychain.read(Self.uploadDefaultsAccount)
            .flatMap { try? JSONDecoder().decode(UploadOptions.self, from: $0) } ?? UploadOptions()
    }

    public func saveUploadDefaults(_ options: UploadOptions) {
        guard let data = try? JSONEncoder().encode(options) else { return }
        try? keychain.write(data, account: Self.uploadDefaultsAccount)
    }
}
