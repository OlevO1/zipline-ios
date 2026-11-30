import Foundation
import os
import Security
import ZiplineKit

/// Generic password items under the `xyz.olevo.zipline` service. The token lives only here.
struct KeychainStore: Sendable {
    static let service = "xyz.olevo.zipline"
    static let appGroup = "group.xyz.olevo.zipline"
    static let sharedGroupSuffix = "xyz.olevo.zipline.shared"

    let mode: CredentialSharingMode

    func read(_ account: String) -> Data? {
        var query = item(account)
        query[kSecReturnData as String] = true
        query[kSecReturnAttributes as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let found = out as? [String: Any] else { return nil }
        // Items written by older builds were AfterFirstUnlock (in backups too): move them to this-device-only, once.
        let thisDeviceOnly = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String
        if found[kSecAttrAccessible as String] as? String != thisDeviceOnly {
            let migrate = [kSecAttrAccessible as String: thisDeviceOnly]
            SecItemUpdate(item(account) as CFDictionary, migrate as CFDictionary)
        }
        return found[kSecValueData as String] as? Data
    }

    /// Updates the item if it exists, otherwise creates it: the old value isn't lost if the write fails.
    func write(_ data: Data, account: String) throws(ZiplineError) {
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(item(account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(item(account).merging(attributes) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            Logger.auth.error("Keychain write failed: \(status, privacy: .public)")
            throw .file("Couldn't save to the Keychain (\(status)).")
        }
    }

    func delete(_ account: String) {
        SecItemDelete(item(account) as CFDictionary)
    }

    private func item(_ account: String) -> [String: Any] {
        var item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: account,
        ]
        if let accessGroup { item[kSecAttrAccessGroup as String] = accessGroup }
        return item
    }

    /// `nil` = the signature's default group. With a wildcard profile this is `TEAMID.*`, which both the app and the extension see.
    private var accessGroup: String? {
        switch mode {
        case .defaultGroup, .local: nil
        case .explicitGroup: Self.teamID.map { "\($0).\(Self.sharedGroupSuffix)" }
        case .appGroup: Self.appGroup
        }
    }

    /// The group of an item written without a group (e.g. `ABCDE12345.*` or `ABCDE12345.xyz.olevo.zipline`).
    static func defaultAccessGroup() -> String? {
        let probe: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service + ".probe",
            kSecAttrAccount as String: Bundle.main.bundleIdentifier ?? "probe",
        ]
        SecItemDelete(probe as CFDictionary)
        let attributes: [String: Any] = [
            kSecValueData as String: Data([0]),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecReturnAttributes as String: true,
        ]
        var out: CFTypeRef?
        guard SecItemAdd(probe.merging(attributes) { $1 } as CFDictionary, &out) == errSecSuccess else { return nil }
        SecItemDelete(probe as CFDictionary)
        return (out as? [String: Any])?[kSecAttrAccessGroup as String] as? String
    }

    /// The signing team's identifier: the first component of the default group.
    static let teamID: String? = defaultAccessGroup()?.split(separator: ".").first.map(String.init)
}
