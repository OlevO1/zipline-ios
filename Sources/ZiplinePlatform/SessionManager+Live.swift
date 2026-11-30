import Foundation
import os
import ZiplineKit

extension SessionManager {
    /// The session of the app and the share extension: Keychain store, URLSession, and deleting local data on sign-out
    /// (the store deletes the sign-in and the upload defaults itself).
    @MainActor public static func live() -> SessionManager {
        SessionManager(store: CredentialStore.shared, transport: URLSessionTransport.shared, clientInfo: .current) {
            URLCache.shared.removeAllCachedResponses()
            ImageLoader.removeAll()
            UploadStaging.removeAll()
            AvatarCache.save(nil)
            Logger.auth.info("sign-out: local cache and upload temp files deleted")
        }
    }
}
